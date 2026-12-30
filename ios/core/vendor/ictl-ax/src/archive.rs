//! NSKeyedArchiver archives: decoding into [`Obj`], with the classes remoteAXService uses kept as objects, and
//! encoding the few values the host sends.
//!
//! `ns-keyed-archive` (which idevice uses) returns instances of custom classes unresolved and turns integer
//! dictionary keys into strings, so this is a small reader and writer of its own.

use std::borrow::Cow;
use std::collections::HashMap;
use std::io::Cursor;
use std::ops::Range;

use plist::{Dictionary, Uid, Value};

use crate::{AxError, Result};

/// A decoded archive value
#[derive(Debug, Clone, PartialEq)]
pub enum Obj {
    Null,
    Bool(bool),
    /// Wide enough for both signed values and object IDs above `i64::MAX`
    Int(i128),
    Real(f64),
    Str(String),
    Data(Vec<u8>),
    Array(Vec<Obj>),
    /// Keys keep their decoded type (remoteAXService keys attributes by integer)
    Dict(Vec<(Obj, Obj)>),
    /// `NSValue` holding a CGRect: x, y, width, height
    Rect(f64, f64, f64, f64),
    /// `NSValue` holding a CGPoint
    Point(f64, f64),
    /// An instance of any other class, its fields resolved
    Object {
        class: String,
        fields: Vec<(String, Obj)>,
    },
}

impl Obj {
    pub fn as_str(&self) -> Option<&str> {
        match self {
            Self::Str(s) => Some(s),
            _ => None,
        }
    }

    pub fn as_int(&self) -> Option<i128> {
        match self {
            Self::Int(i) => Some(*i),
            Self::Bool(b) => Some(i128::from(*b)),
            Self::Real(f) if f.fract() == 0.0 => Some(*f as i128),
            _ => None,
        }
    }

    pub fn as_bool(&self) -> Option<bool> {
        match self {
            Self::Bool(b) => Some(*b),
            Self::Int(i) => Some(*i != 0),
            _ => None,
        }
    }

    pub fn as_array(&self) -> Option<&[Obj]> {
        match self {
            Self::Array(a) => Some(a),
            _ => None,
        }
    }

    /// A field of an object, or the value under a string key of a dictionary
    pub fn field(&self, name: &str) -> Option<&Obj> {
        match self {
            Self::Object { fields, .. } => fields.iter().find(|(k, _)| k == name).map(|(_, v)| v),
            Self::Dict(entries) => entries.iter().find(|(k, _)| k.as_str() == Some(name)).map(|(_, v)| v),
            _ => None,
        }
    }

    pub fn class(&self) -> Option<&str> {
        match self {
            Self::Object { class, .. } => Some(class),
            _ => None,
        }
    }
}

/// Deeper than this is garbage: such a value reads as [`Obj::Null`]
const MAX_DEPTH: usize = 200;

/// Values an archive may decode to, per byte of it (plus a floor). Each reference in an archive takes at least a
/// byte, so a real one stays well below this; one whose objects share children over and over (a DAG built to blow
/// up, `2^depth` values from a few hundred bytes) is refused instead of decoded for ever
const BUDGET_PER_BYTE: usize = 8;
const BUDGET_FLOOR: usize = 10_000;

/// Zero-copy fast path for [`decode_root_string`]: borrows an ASCII root string (direct or `NS.string` dictionary)
/// directly from a `bplist00` `NSKeyedArchiver` payload without constructing `plist::Value`. Returns `None` for
/// non-`bplist00`, UTF-16, `"$null"`, or unexpected layouts so callers fall back to [`decode_root_string_fallback`].
pub(crate) fn probe_root_string(bytes: &[u8]) -> Option<&str> {
    let bp = Bplist::parse(bytes)?;
    let objects_idx = bp.dict_lookup(bp.top_object, "$objects")??;
    if !bp.is_array(objects_idx) {
        return None;
    }
    let top_dict = bp.dict_lookup(bp.top_object, "$top")??;
    let raw_root = match bp.dict_lookup(top_dict, "root")? {
        Some(v) => v,
        None => bp.dict_single_value(top_dict)?,
    };
    let root_idx = bp.resolve_one_uid(objects_idx, raw_root)?;
    if let Some(s) = bp.as_ascii_str(root_idx) {
        return (s != "$null").then_some(s);
    }
    let raw_str = bp.dict_lookup(root_idx, "NS.string")??;
    let resolved = bp.resolve_one_uid(objects_idx, raw_str)?;
    bp.as_ascii_str(resolved)
}

/// Decodes an archive whose root is a scalar string (such as a DTX invocation selector) without constructing a
/// full `Reader`, cycle-tracking `HashSet`, or intermediate [`Obj`]. Borrows directly from `bplist00` bytes on
/// the common ASCII path and falls back to `plist::Value::from_reader` otherwise.
pub(crate) fn decode_root_string(bytes: &[u8]) -> Option<Cow<'_, str>> {
    if let Some(s) = probe_root_string(bytes) {
        return Some(Cow::Borrowed(s));
    }
    decode_root_string_fallback(bytes).map(Cow::Owned)
}

fn decode_root_string_fallback(bytes: &[u8]) -> Option<String> {
    let top = Value::from_reader(Cursor::new(bytes)).ok()?;
    let dict = top.as_dictionary()?;
    let objects = dict.get("$objects")?.as_array()?;
    let root = dict.get("$top")?.as_dictionary().and_then(|t| t.get("root").or_else(|| t.values().next()))?;
    let val = match root {
        Value::Uid(u) => objects.get(usize::try_from(u.get()).ok()?)?,
        other => other,
    };
    match val {
        Value::String(s) if s != "$null" => Some(s.clone()),
        Value::Dictionary(d) => {
            let s = d.get("NS.string")?;
            let resolved = match s {
                Value::Uid(u) => objects.get(usize::try_from(u.get()).ok()?)?,
                other => other,
            };
            resolved.as_string().map(str::to_owned)
        }
        _ => None,
    }
}

/// Zero-copy top-level random-access view of an Apple `bplist00` binary plist.
///
/// Reads only the trailer, offset table entries, and specifically queried top-level objects so callers can inspect a
/// few header fields of a multi-megabyte `NSKeyedArchiver` payload without parsing its `$objects` table or cloning
/// embedded `NSData`. Every malformed, oversized, non-ASCII, or unsupported structure returns `None` so callers can
/// safely fall back to full [`decode`].
struct Bplist<'a> {
    bytes: &'a [u8],
    offset_size: u8,
    ref_size: u8,
    num_objects: u64,
    top_object: u64,
    offset_table_offset: usize,
}

impl<'a> Bplist<'a> {
    fn parse(bytes: &'a [u8]) -> Option<Self> {
        if bytes.len() < 40 || &bytes[..8] != b"bplist00" {
            return None;
        }
        let trailer_start = bytes.len() - 32;
        let trailer = &bytes[trailer_start..];
        let offset_size = trailer[6];
        let ref_size = trailer[7];
        if !matches!(offset_size, 1 | 2 | 3 | 4 | 8) || !matches!(ref_size, 1 | 2 | 3 | 4 | 8) {
            return None;
        }
        let num_objects = u64::from_be_bytes(trailer[8..16].try_into().ok()?);
        let top_object = u64::from_be_bytes(trailer[16..24].try_into().ok()?);
        let offset_table_offset = usize::try_from(u64::from_be_bytes(trailer[24..32].try_into().ok()?)).ok()?;
        if offset_table_offset < 8 || offset_table_offset > trailer_start || top_object >= num_objects {
            return None;
        }
        let offset_table_bytes = usize::try_from(num_objects.checked_mul(u64::from(offset_size))?).ok()?;
        if offset_table_offset.checked_add(offset_table_bytes)? > trailer_start {
            return None;
        }
        Some(Self { bytes, offset_size, ref_size, num_objects, top_object, offset_table_offset })
    }

    fn data_area(&self) -> &'a [u8] {
        &self.bytes[..self.offset_table_offset]
    }

    fn read_uint(&self, buf: &[u8], pos: usize, size: u8) -> Option<u64> {
        let n = usize::from(size);
        let end = pos.checked_add(n)?;
        let slice = buf.get(pos..end)?;
        let mut raw = [0u8; 8];
        raw[8 - n..].copy_from_slice(slice);
        Some(u64::from_be_bytes(raw))
    }

    fn object_offset(&self, index: u64) -> Option<usize> {
        if index >= self.num_objects {
            return None;
        }
        let entry_off = usize::try_from(index.checked_mul(u64::from(self.offset_size))?).ok()?;
        let pos = self.offset_table_offset.checked_add(entry_off)?;
        let off = usize::try_from(self.read_uint(self.bytes, pos, self.offset_size)?).ok()?;
        (8..self.offset_table_offset).contains(&off).then_some(off)
    }

    fn read_len(&self, marker_pos: usize, size_nibble: u8) -> Option<(usize, usize)> {
        if size_nibble < 0x0f {
            return Some((usize::from(size_nibble), marker_pos.checked_add(1)?));
        }
        let data = self.data_area();
        let int_marker = *data.get(marker_pos.checked_add(1)?)?;
        if int_marker & 0xf0 != 0x10 {
            return None;
        }
        let exp = int_marker & 0x0f;
        if exp > 3 {
            return None;
        }
        let byte_len = 1u8 << exp;
        let len_pos = marker_pos.checked_add(2)?;
        let len = usize::try_from(self.read_uint(data, len_pos, byte_len)?).ok()?;
        Some((len, len_pos.checked_add(usize::from(byte_len))?))
    }

    fn as_ascii_str(&self, index: u64) -> Option<&'a str> {
        let data = self.data_area();
        let pos = self.object_offset(index)?;
        let marker = *data.get(pos)?;
        if marker & 0xf0 != 0x50 {
            return None;
        }
        let (len, body) = self.read_len(pos, marker & 0x0f)?;
        let end = body.checked_add(len)?;
        let slice = data.get(body..end)?;
        slice.is_ascii().then(|| std::str::from_utf8(slice).ok()).flatten()
    }

    fn is_array(&self, index: u64) -> bool {
        let Some(pos) = self.object_offset(index) else {
            return false;
        };
        self.data_area().get(pos).is_some_and(|m| m & 0xf0 == 0xa0)
    }

    fn as_data_range(&self, index: u64) -> Option<Range<usize>> {
        let data = self.data_area();
        let pos = self.object_offset(index)?;
        let marker = *data.get(pos)?;
        if marker & 0xf0 != 0x40 {
            return None;
        }
        let (len, body) = self.read_len(pos, marker & 0x0f)?;
        let end = body.checked_add(len)?;
        (end <= data.len()).then_some(body..end)
    }

    fn as_data(&self, index: u64) -> Option<&'a [u8]> {
        self.data_area().get(self.as_data_range(index)?)
    }

    fn as_uid(&self, index: u64) -> Option<u64> {
        let data = self.data_area();
        let pos = self.object_offset(index)?;
        let marker = *data.get(pos)?;
        if marker & 0xf0 != 0x80 {
            return None;
        }
        let n = marker & 0x0f;
        if n >= 8 {
            return None;
        }
        let byte_len = usize::from(n) + 1;
        let start = pos.checked_add(1)?;
        let end = start.checked_add(byte_len)?;
        let mut raw = [0u8; 8];
        raw[8 - byte_len..].copy_from_slice(data.get(start..end)?);
        Some(u64::from_be_bytes(raw))
    }

    fn as_int(&self, index: u64) -> Option<i128> {
        let data = self.data_area();
        let pos = self.object_offset(index)?;
        let marker = *data.get(pos)?;
        let body = pos.checked_add(1)?;
        match marker {
            0x10 => Some(i128::from(*data.get(body)?)),
            0x11 => {
                let s = data.get(body..body.checked_add(2)?)?;
                Some(i128::from(u16::from_be_bytes([s[0], s[1]])))
            }
            0x12 => {
                let s = data.get(body..body.checked_add(4)?)?;
                Some(i128::from(u32::from_be_bytes([s[0], s[1], s[2], s[3]])))
            }
            0x13 => {
                let s = data.get(body..body.checked_add(8)?)?;
                Some(i128::from(i64::from_be_bytes(s.try_into().ok()?)))
            }
            0x14 => {
                let s = data.get(body..body.checked_add(16)?)?;
                let val = i128::from_be_bytes(s.try_into().ok()?);
                u64::try_from(val).ok().map(i128::from)
            }
            _ => None,
        }
    }

    fn array_get(&self, arr_idx: u64, elem_idx: u64) -> Option<u64> {
        let data = self.data_area();
        let pos = self.object_offset(arr_idx)?;
        let marker = *data.get(pos)?;
        if marker & 0xf0 != 0xa0 {
            return None;
        }
        let (len, body) = self.read_len(pos, marker & 0x0f)?;
        let elem = usize::try_from(elem_idx).ok()?;
        if elem >= len {
            return None;
        }
        let ref_size = usize::from(self.ref_size);
        let total_bytes = len.checked_mul(ref_size)?;
        if body.checked_add(total_bytes)? > data.len() {
            return None;
        }
        let ref_pos = body.checked_add(elem.checked_mul(ref_size)?)?;
        let target = self.read_uint(data, ref_pos, self.ref_size)?;
        (target < self.num_objects).then_some(target)
    }

    /// Looks up `key` in a small ASCII-keyed dictionary.
    ///
    /// Returns `None` if `dict_idx` is not a valid small ASCII-keyed dictionary (signaling fallback to full decode),
    /// `Some(None)` if the dictionary is valid and omits `key`, or `Some(Some(val_idx))` if found.
    fn dict_lookup(&self, dict_idx: u64, key: &str) -> Option<Option<u64>> {
        const MAX_PROBE_DICT_ENTRIES: usize = 256;
        let data = self.data_area();
        let pos = self.object_offset(dict_idx)?;
        let marker = *data.get(pos)?;
        if marker & 0xf0 != 0xd0 {
            return None;
        }
        let (len, body) = self.read_len(pos, marker & 0x0f)?;
        if len > MAX_PROBE_DICT_ENTRIES {
            return None;
        }
        let ref_size = usize::from(self.ref_size);
        let keys_bytes = len.checked_mul(ref_size)?;
        let vals_start = body.checked_add(keys_bytes)?;
        let vals_end = vals_start.checked_add(keys_bytes)?;
        if vals_end > data.len() {
            return None;
        }
        let mut found = None;
        for i in 0..len {
            let k_ref = self.read_uint(data, body + i * ref_size, self.ref_size)?;
            let v_ref = self.read_uint(data, vals_start + i * ref_size, self.ref_size)?;
            if k_ref >= self.num_objects || v_ref >= self.num_objects {
                return None;
            }
            let k = self.as_ascii_str(k_ref)?;
            if k == key {
                found = Some(v_ref);
            }
        }
        Some(found)
    }

    fn dict_single_value(&self, dict_idx: u64) -> Option<u64> {
        let data = self.data_area();
        let pos = self.object_offset(dict_idx)?;
        let marker = *data.get(pos)?;
        if marker & 0xf0 != 0xd0 {
            return None;
        }
        let (len, body) = self.read_len(pos, marker & 0x0f)?;
        if len != 1 {
            return None;
        }
        let ref_size = usize::from(self.ref_size);
        let val_pos = body.checked_add(ref_size)?;
        let val_ref = self.read_uint(data, val_pos, self.ref_size)?;
        (val_ref < self.num_objects).then_some(val_ref)
    }

    fn resolve_one_uid(&self, objects_idx: u64, idx: u64) -> Option<u64> {
        match self.as_uid(idx) {
            Some(u) => self.array_get(objects_idx, u),
            None => Some(idx),
        }
    }

    fn resolve_uid(&self, objects_idx: u64, mut idx: u64) -> Option<u64> {
        const MAX_UID_HOPS: usize = 4;
        for _ in 0..MAX_UID_HOPS {
            let Some(u) = self.as_uid(idx) else {
                return Some(idx);
            };
            idx = self.array_get(objects_idx, u)?;
        }
        self.as_uid(idx).is_none().then_some(idx)
    }

    fn archive_root(&self) -> Option<(u64, u64)> {
        let objects_idx = self.dict_lookup(self.top_object, "$objects")??;
        if !self.is_array(objects_idx) {
            return None;
        }
        let top_dict = self.dict_lookup(self.top_object, "$top")??;
        let raw_root = match self.dict_lookup(top_dict, "root")? {
            Some(v) => v,
            None => self.dict_single_value(top_dict)?,
        };
        let root_idx = self.resolve_uid(objects_idx, raw_root)?;
        Some((objects_idx, root_idx))
    }

    fn class_name(&self, objects_idx: u64, dict_idx: u64) -> Option<&'a str> {
        let class_val = self.dict_lookup(dict_idx, "$class")??;
        let class_uid = self.as_uid(class_val)?;
        let class_dict = self.array_get(objects_idx, class_uid)?;
        let name_val = self.dict_lookup(class_dict, "$classname")??;
        self.as_ascii_str(name_val)
    }

    fn opt_int_field(&self, objects_idx: u64, dict_idx: u64, key: &str) -> Option<i64> {
        match self.dict_lookup(dict_idx, key)? {
            None => Some(0),
            Some(raw_val) => {
                let resolved = self.resolve_uid(objects_idx, raw_val)?;
                if self.as_ascii_str(resolved) == Some("$null") {
                    return Some(0);
                }
                self.as_int(resolved).map(|v| v as i64)
            }
        }
    }
}

/// Borrows the raw inner byte slice from a `bplist00` `NSKeyedArchiver` wrapper whose root is `NSData` / `NSMutableData`
/// without parsing the whole plist or cloning the embedded data. Returns `None` on non-`bplist00` or unexpected inputs
/// so the caller falls back to full [`decode`].
pub(crate) fn probe_root_data(bytes: &[u8]) -> Option<&[u8]> {
    let bp = Bplist::parse(bytes)?;
    let (objects_idx, root_idx) = bp.archive_root()?;
    if let Some(data) = bp.as_data(root_idx) {
        return Some(data);
    }
    let class = bp.class_name(objects_idx, root_idx)?;
    if !matches!(class, "NSData" | "NSMutableData") {
        return None;
    }
    let raw_data = bp.dict_lookup(root_idx, "NS.data")??;
    let resolved = bp.resolve_uid(objects_idx, raw_data)?;
    bp.as_data(resolved)
}

/// Probes only the top-level `(associatedRequestType, notification)` integers of a `bplist00`-archived
/// `AXPTranslatorResponse` without walking `resultData` or parsing `$objects`.
///
/// Returns `None` if the input is not a `bplist00` `AXPTranslatorResponse` or any queried field has an unexpected
/// representation, signaling the caller to fall back to full [`decode`].
pub(crate) fn probe_response_header(inner_bytes: &[u8]) -> Option<(i64, i64)> {
    let bp = Bplist::parse(inner_bytes)?;
    let (objects_idx, root_idx) = bp.archive_root()?;
    if bp.class_name(objects_idx, root_idx)? != "AXPTranslatorResponse" {
        return None;
    }
    let request_type = bp.opt_int_field(objects_idx, root_idx, "associatedRequestType")?;
    let notification = bp.opt_int_field(objects_idx, root_idx, "notification")?;
    Some((request_type, notification))
}

/// Decodes one archive
pub fn decode(bytes: &[u8]) -> Result<Obj> {
    decode_within(bytes, bytes.len().saturating_mul(BUDGET_PER_BYTE).saturating_add(BUDGET_FLOOR)).map(|(o, _)| o)
}

/// [`decode`] with at most `budget` values; also how many it took
fn decode_within(bytes: &[u8], budget: usize) -> Result<(Obj, usize)> {
    let top = Value::from_reader(Cursor::new(bytes)).map_err(|e| AxError::Archive(e.to_string()))?;
    let dict = top.as_dictionary().ok_or_else(|| AxError::Archive("not a dictionary".into()))?;
    let objects =
        dict.get("$objects").and_then(Value::as_array).ok_or_else(|| AxError::Archive("no $objects".into()))?;
    let root = dict
        .get("$top")
        .and_then(Value::as_dictionary)
        .and_then(|t| t.get("root").or_else(|| t.values().next()))
        .ok_or_else(|| AxError::Archive("no $top root".into()))?;
    let reader = Reader {
        objects,
        visiting: Default::default(),
        exhausted: std::cell::Cell::new(false),
        budget: std::cell::Cell::new(budget),
    };
    let obj = reader.resolve(root, 0);
    if reader.exhausted.get() {
        return Err(AxError::Archive("too many values for its size".into()));
    }
    Ok((obj, budget - reader.budget.get()))
}

struct Reader<'a> {
    objects: &'a [Value],
    /// The objects being decoded on the way down: one that refers back to one of them is a cycle, read as
    /// [`Obj::Null`]
    visiting: std::cell::RefCell<std::collections::HashSet<u64>>,
    /// Values still to be decoded ([`BUDGET_PER_BYTE`]); at 0 everything reads as [`Obj::Null`] and the archive is
    /// refused
    budget: std::cell::Cell<usize>,
    /// A value was left out for want of [`Self::budget`] (one that used the last of it exactly is fine)
    exhausted: std::cell::Cell<bool>,
}

impl Reader<'_> {
    fn resolve(&self, v: &Value, depth: usize) -> Obj {
        if depth > MAX_DEPTH {
            return Obj::Null;
        }
        if self.budget.get() == 0 {
            self.exhausted.set(true);
            return Obj::Null;
        }
        self.budget.set(self.budget.get() - 1);
        match v {
            // (on a 32-bit target a UID past usize isn't truncated to another object)
            Value::Uid(u) => match usize::try_from(u.get()).ok().and_then(|i| self.objects.get(i)) {
                Some(Value::String(s)) if s == "$null" => Obj::Null,
                Some(o) => {
                    if !self.visiting.borrow_mut().insert(u.get()) {
                        return Obj::Null;
                    }
                    let r = self.resolve(o, depth + 1);
                    self.visiting.borrow_mut().remove(&u.get());
                    r
                }
                None => Obj::Null,
            },
            Value::Boolean(b) => Obj::Bool(*b),
            Value::Integer(i) => {
                Obj::Int(i.as_signed().map(i128::from).or_else(|| i.as_unsigned().map(i128::from)).unwrap_or(0))
            }
            Value::Real(f) => Obj::Real(*f),
            Value::String(s) => Obj::Str(s.clone()),
            Value::Data(d) => Obj::Data(d.clone()),
            Value::Array(a) => Obj::Array(a.iter().map(|x| self.resolve(x, depth + 1)).collect()),
            Value::Dictionary(d) => self.instance(d, depth),
            _ => Obj::Null,
        }
    }

    fn class_name(&self, d: &Dictionary) -> &str {
        d.get("$class")
            .and_then(|c| match c {
                Value::Uid(u) => usize::try_from(u.get()).ok().and_then(|i| self.objects.get(i)),
                _ => None,
            })
            .and_then(Value::as_dictionary)
            .and_then(|c| c.get("$classname"))
            .and_then(Value::as_string)
            .unwrap_or("")
    }

    fn list(&self, d: &Dictionary, key: &str, depth: usize) -> Vec<Obj> {
        d.get(key)
            .and_then(Value::as_array)
            .map(|a| a.iter().map(|x| self.resolve(x, depth + 1)).collect())
            .unwrap_or_default()
    }

    fn instance(&self, d: &Dictionary, depth: usize) -> Obj {
        let class = self.class_name(d);
        match class {
            "NSDictionary" | "NSMutableDictionary" => {
                let keys = self.list(d, "NS.keys", depth);
                let values = self.list(d, "NS.objects", depth);
                Obj::Dict(keys.into_iter().zip(values).collect())
            }
            "NSArray" | "NSMutableArray" | "NSSet" | "NSMutableSet" | "NSOrderedSet" | "NSMutableOrderedSet" => {
                Obj::Array(self.list(d, "NS.objects", depth))
            }
            "NSString" | "NSMutableString" => {
                d.get("NS.string").map(|s| self.resolve(s, depth + 1)).unwrap_or(Obj::Str(String::new()))
            }
            "NSAttributedString" | "NSMutableAttributedString" => {
                d.get("NSString").map(|s| self.resolve(s, depth + 1)).unwrap_or(Obj::Str(String::new()))
            }
            "NSData" | "NSMutableData" => d.get("NS.data").map(|s| self.resolve(s, depth + 1)).unwrap_or(Obj::Null),
            "NSValue" => {
                let text =
                    |key| d.get(key).map(|v| self.resolve(v, depth + 1)).and_then(|o| o.as_str().map(str::to_owned));
                if let Some(n) = text("NS.rectval").map(|s| numbers(&s)).filter(|n| n.len() == 4) {
                    Obj::Rect(n[0], n[1], n[2], n[3])
                } else if let Some(n) = text("NS.pointval").map(|s| numbers(&s)).filter(|n| n.len() == 2) {
                    Obj::Point(n[0], n[1])
                } else {
                    self.object(class.to_owned(), d, depth)
                }
            }
            _ => self.object(class.to_owned(), d, depth),
        }
    }

    fn object(&self, class: String, d: &Dictionary, depth: usize) -> Obj {
        let fields =
            d.iter().filter(|(k, _)| *k != "$class").map(|(k, v)| (k.clone(), self.resolve(v, depth + 1))).collect();
        Obj::Object { class, fields }
    }
}

/// The numbers in NSStringFromRect's `{{x, y}, {w, h}}` or NSStringFromPoint's `{x, y}`
fn numbers(s: &str) -> Vec<f64> {
    s.split(|c: char| !(c.is_ascii_digit() || matches!(c, '.' | '-' | '+' | 'e' | 'E')))
        .filter_map(|t| t.parse::<f64>().ok())
        .filter(|n| n.is_finite())
        .collect()
}

/// Builds one archive the way NSKeyedArchiver lays it out
struct Writer {
    objects: Vec<Value>,
    classes: HashMap<String, Uid>,
}

impl Writer {
    fn new() -> Self {
        Self { objects: vec![Value::String("$null".into())], classes: HashMap::new() }
    }

    fn add(&mut self, v: Value) -> Uid {
        self.objects.push(v);
        Uid::new(self.objects.len() as u64 - 1)
    }

    fn class(&mut self, name: &str) -> Uid {
        if let Some(u) = self.classes.get(name) {
            return *u;
        }
        let mut d = Dictionary::new();
        d.insert("$classname".into(), Value::String(name.into()));
        d.insert("$classes".into(), Value::Array(vec![Value::String(name.into()), Value::String("NSObject".into())]));
        let u = self.add(Value::Dictionary(d));
        self.classes.insert(name.into(), u);
        u
    }

    fn finish(self, root: Uid) -> Vec<u8> {
        let mut top = Dictionary::new();
        top.insert("root".into(), Value::Uid(root));
        let mut d = Dictionary::new();
        d.insert("$archiver".into(), Value::String("NSKeyedArchiver".into()));
        d.insert("$version".into(), Value::Integer(100_000u64.into()));
        d.insert("$top".into(), Value::Dictionary(top));
        d.insert("$objects".into(), Value::Array(self.objects));
        let mut out = Vec::new();
        // writing a plist into a Vec cannot fail
        plist::to_writer_binary(&mut out, &Value::Dictionary(d)).expect("plist into memory");
        out
    }
}

/// An archived scalar (a bool, an integer, a string) as the root
pub fn encode_scalar(v: Value) -> Vec<u8> {
    let mut w = Writer::new();
    let root = w.add(v);
    w.finish(root)
}

/// Archived bytes: an NSData
pub fn encode_data(bytes: &[u8]) -> Vec<u8> {
    encode_scalar(Value::Data(bytes.to_vec()))
}

/// An archived NSDictionary of string keys and integer values
pub fn encode_int_dict(entries: &[(&str, i64)]) -> Vec<u8> {
    let mut w = Writer::new();
    let keys: Vec<Value> = entries.iter().map(|(k, _)| Value::Uid(w.add(Value::String((*k).into())))).collect();
    let values: Vec<Value> = entries.iter().map(|(_, v)| Value::Uid(w.add(Value::Integer((*v).into())))).collect();
    let class = w.class("NSDictionary");
    let mut d = Dictionary::new();
    d.insert("NS.keys".into(), Value::Array(keys));
    d.insert("NS.objects".into(), Value::Array(values));
    d.insert("$class".into(), Value::Uid(class));
    let root = w.add(Value::Dictionary(d));
    w.finish(root)
}

/// A request parameter
#[derive(Debug, Clone, PartialEq)]
pub enum Param {
    Int(i64),
    Ints(Vec<i64>),
    /// An `NSValue` holding a CGPoint: x, y
    Point(f64, f64),
}

/// An element as the phone names it: its process and an ID unique within it
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct ObjectRef {
    pub pid: i64,
    pub id: u64,
    pub is_app: bool,
}

/// Sentinel values chosen so `plist::BinaryWriter` emits dedicated fixed-width integer objects (`0x13` for 8-byte
/// signed `i64`, `0x14` for 16-byte signed `i128` covering `u64 > i64::MAX`) without deduplicating against any other
/// integer in an attribute request.
const PID_SENTINEL: i64 = -0x517C_C1B7_2722_0A95;
const ID64_SENTINEL: u64 = 0x5A3E_1C7B_9D2F_4E61;
const ID128_SENTINEL: u64 = 0xA53E_1C7B_9D2F_4E61;
const MAX_TEMPLATE_CACHE: usize = 16;

fn collides_with_sentinel(v: i64) -> bool {
    v == PID_SENTINEL || v == ID64_SENTINEL as i64
}

struct RequestTemplateBytes {
    /// Pre-encoded outer `NSKeyedArchiver` (`encode_data(&inner)`) containing the fixed-width inner
    /// `AXPTranslatorRequest` verbatim at `inner_range`.
    outer: Vec<u8>,
    inner_range: Range<usize>,
    /// Offsets relative to `inner_range.start` (structurally anchored via `Bplist::parse`).
    pid_offset: usize,
    id_offset: usize,
    is_app_offset: usize,
}

impl RequestTemplateBytes {
    fn build(
        request_type: i64,
        attribute: i64,
        attrs: &[i64],
        client_type: i64,
        id_sentinel: u64,
        wide_id: bool,
    ) -> Option<Self> {
        let sentinel = ObjectRef { pid: PID_SENTINEL, id: id_sentinel, is_app: true };
        let params = [("attributes", Param::Ints(attrs.to_vec()))];
        let inner = encode_request_dynamic(request_type, attribute, Some(sentinel), &params, client_type);
        let bp = Bplist::parse(&inner)?;
        let (objects_idx, root_idx) = bp.archive_root()?;
        let trans_ref = bp.dict_lookup(root_idx, "translation")??;
        let trans_idx = bp.resolve_uid(objects_idx, trans_ref)?;

        let pid_idx = bp.dict_lookup(trans_idx, "pid")??;
        let pid_pos = bp.object_offset(pid_idx)?;
        if inner.get(pid_pos) != Some(&0x13) || inner.get(pid_pos + 1..pid_pos + 9) != Some(&PID_SENTINEL.to_be_bytes())
        {
            return None;
        }
        let pid_offset = pid_pos + 1;

        let id_ref = bp.dict_lookup(trans_idx, "objectID")??;
        let id_idx = bp.resolve_uid(objects_idx, id_ref)?;
        let id_pos = bp.object_offset(id_idx)?;
        let id_offset = if wide_id {
            if inner.get(id_pos) != Some(&0x14)
                || inner.get(id_pos + 1..id_pos + 9) != Some(&[0u8; 8])
                || inner.get(id_pos + 9..id_pos + 17) != Some(&id_sentinel.to_be_bytes())
            {
                return None;
            }
            id_pos + 9
        } else {
            if inner.get(id_pos) != Some(&0x13) || inner.get(id_pos + 1..id_pos + 9) != Some(&id_sentinel.to_be_bytes())
            {
                return None;
            }
            id_pos + 1
        };

        let is_app_idx = bp.dict_lookup(trans_idx, "isApplicationElement")??;
        let did_pop_idx = bp.dict_lookup(trans_idx, "didPopuldateAppInfo")??;
        if is_app_idx == did_pop_idx || pid_idx == id_idx || pid_idx == is_app_idx || id_idx == is_app_idx {
            return None;
        }
        let is_app_offset = bp.object_offset(is_app_idx)?;
        if inner.get(is_app_offset) != Some(&0x09) {
            return None;
        }

        // Pre-encode the outer `NSData` archive wrapper once and anchor the verbatim inner slice inside it.
        let outer = encode_data(&inner);
        let outer_bp = Bplist::parse(&outer)?;
        let (_, outer_root) = outer_bp.archive_root()?;
        let inner_range = outer_bp.as_data_range(outer_root)?;
        if outer.get(inner_range.clone()) != Some(inner.as_slice()) {
            return None;
        }
        let outer_pid = inner_range.start.checked_add(pid_offset)?;
        let outer_id = inner_range.start.checked_add(id_offset)?;
        let outer_is_app = inner_range.start.checked_add(is_app_offset)?;
        if outer.get(outer_pid..outer_pid.checked_add(8)?) != Some(&PID_SENTINEL.to_be_bytes())
            || outer.get(outer_id..outer_id.checked_add(8)?) != Some(&id_sentinel.to_be_bytes())
            || outer.get(outer_is_app) != Some(&0x09)
        {
            return None;
        }

        Some(Self { outer, inner_range, pid_offset, id_offset, is_app_offset })
    }

    fn instantiate_inner(&self, o: ObjectRef) -> Vec<u8> {
        let mut out = self.outer[self.inner_range.clone()].to_vec();
        out[self.pid_offset..self.pid_offset + 8].copy_from_slice(&o.pid.to_be_bytes());
        out[self.id_offset..self.id_offset + 8].copy_from_slice(&o.id.to_be_bytes());
        out[self.is_app_offset] = if o.is_app { 0x09 } else { 0x08 };
        out
    }

    fn outer_len(&self) -> usize {
        self.outer.len()
    }

    fn write_outer_into(&self, o: ObjectRef, out: &mut Vec<u8>) {
        let base = out.len();
        out.extend_from_slice(&self.outer);
        let inner_base = base + self.inner_range.start;
        out[inner_base + self.pid_offset..inner_base + self.pid_offset + 8].copy_from_slice(&o.pid.to_be_bytes());
        out[inner_base + self.id_offset..inner_base + self.id_offset + 8].copy_from_slice(&o.id.to_be_bytes());
        out[inner_base + self.is_app_offset] = if o.is_app { 0x09 } else { 0x08 };
    }
}

struct AttrRequestTemplate {
    request_type: i64,
    attribute: i64,
    client_type: i64,
    attrs: Vec<i64>,
    /// Fixed-width `bplist00` template using an 8-byte `0x13` integer slot for `objectID <= i64::MAX as u64`.
    i64_id: RequestTemplateBytes,
    /// Fixed-width `bplist00` template using a 16-byte `0x14` integer slot for `objectID > i64::MAX as u64`.
    u64_id: RequestTemplateBytes,
}

impl AttrRequestTemplate {
    fn matches(&self, request_type: i64, attribute: i64, client_type: i64, attrs: &[i64]) -> bool {
        self.request_type == request_type
            && self.attribute == attribute
            && self.client_type == client_type
            && self.attrs.as_slice() == attrs
    }

    fn build(request_type: i64, attribute: i64, client_type: i64, attrs: &[i64]) -> Option<Self> {
        if collides_with_sentinel(request_type)
            || collides_with_sentinel(attribute)
            || collides_with_sentinel(client_type)
            || attrs.iter().copied().any(collides_with_sentinel)
        {
            return None;
        }
        let i64_id = RequestTemplateBytes::build(request_type, attribute, attrs, client_type, ID64_SENTINEL, false)?;
        let u64_id = RequestTemplateBytes::build(request_type, attribute, attrs, client_type, ID128_SENTINEL, true)?;
        Some(Self { request_type, attribute, client_type, attrs: attrs.to_vec(), i64_id, u64_id })
    }

    fn select(&self, o: ObjectRef) -> &RequestTemplateBytes {
        if o.id <= i64::MAX as u64 { &self.i64_id } else { &self.u64_id }
    }
}

thread_local! {
    static ATTR_TEMPLATES: std::cell::RefCell<Vec<AttrRequestTemplate>> = const { std::cell::RefCell::new(Vec::new()) };
}

fn with_attr_request_template<R>(
    request_type: i64,
    attribute: i64,
    attrs: &[i64],
    client_type: i64,
    f: impl FnOnce(&AttrRequestTemplate) -> R,
) -> Option<R> {
    ATTR_TEMPLATES.with(|cell| {
        let mut cache = cell.borrow_mut();
        if let Some(pos) = cache.iter().position(|t| t.matches(request_type, attribute, client_type, attrs)) {
            if pos > 0 {
                let tmpl = cache.remove(pos);
                cache.insert(0, tmpl);
            }
            return Some(f(&cache[0]));
        }
        let tmpl = AttrRequestTemplate::build(request_type, attribute, client_type, attrs)?;
        let out = f(&tmpl);
        if cache.len() >= MAX_TEMPLATE_CACHE {
            cache.pop();
        }
        cache.insert(0, tmpl);
        Some(out)
    })
}

fn try_encode_attr_request_template(
    request_type: i64,
    attribute: i64,
    o: ObjectRef,
    attrs: &[i64],
    client_type: i64,
) -> Option<Vec<u8>> {
    with_attr_request_template(request_type, attribute, attrs, client_type, |tmpl| tmpl.select(o).instantiate_inner(o))
}

/// Emits the outer `NSKeyedArchiver` (`encode_data(&encode_request(...))`) bytes for an attribute request directly
/// from the cached combined `bplist00` template, passing `(outer_len, write_into_buf)` to `emit` with zero
/// intermediate heap allocations. Returns `false` if template caching declines (e.g. sentinel collision), in which
/// case `emit` is not called.
pub(crate) fn emit_attr_request_data(
    request_type: i64,
    attribute: i64,
    o: ObjectRef,
    attrs: &[i64],
    client_type: i64,
    emit: impl FnOnce(usize, &dyn Fn(&mut Vec<u8>)),
) -> bool {
    with_attr_request_template(request_type, attribute, attrs, client_type, |tmpl| {
        let bytes = tmpl.select(o);
        let write = |dst: &mut Vec<u8>| bytes.write_outer_into(o, dst);
        emit(bytes.outer_len(), &write);
    })
    .is_some()
}

/// An archived `AXPTranslatorRequest`, with the keys its `encodeWithCoder:` writes
pub fn encode_request(
    request_type: i64,
    attribute: i64,
    object: Option<ObjectRef>,
    params: &[(&str, Param)],
    client_type: i64,
) -> Vec<u8> {
    if let (Some(o), [("attributes", Param::Ints(attrs))]) = (object, params)
        && let Some(bytes) = try_encode_attr_request_template(request_type, attribute, o, attrs, client_type)
    {
        return bytes;
    }
    encode_request_dynamic(request_type, attribute, object, params, client_type)
}

fn encode_request_dynamic(
    request_type: i64,
    attribute: i64,
    object: Option<ObjectRef>,
    params: &[(&str, Param)],
    client_type: i64,
) -> Vec<u8> {
    let mut w = Writer::new();
    let root = w.add(Value::Boolean(false)); // placeholder, replaced below
    let mut d = Dictionary::new();
    d.insert("requestType".into(), Value::Integer(request_type.into()));
    d.insert("attributeType".into(), Value::Integer(attribute.into()));
    d.insert("actionType".into(), Value::Integer(0.into()));
    d.insert("clientType".into(), Value::Integer(client_type.into()));
    let translation = match object {
        Some(o) => {
            let id = w.add(Value::Integer(o.id.into()));
            let class = w.class("AXPTranslationObject");
            let mut t = Dictionary::new();
            t.insert("$class".into(), Value::Uid(class));
            t.insert("bridgeDelegateToken".into(), Value::Uid(Uid::new(0)));
            t.insert("didPopuldateAppInfo".into(), Value::Boolean(false));
            t.insert("isApplicationElement".into(), Value::Boolean(o.is_app));
            t.insert("objectID".into(), Value::Uid(id));
            t.insert("pid".into(), Value::Integer(o.pid.into()));
            t.insert("rawElementData".into(), Value::Uid(Uid::new(0)));
            w.add(Value::Dictionary(t))
        }
        None => Uid::new(0),
    };
    d.insert("translation".into(), Value::Uid(translation));
    let parameters = if params.is_empty() {
        Uid::new(0)
    } else {
        let keys: Vec<Value> = params.iter().map(|(k, _)| Value::Uid(w.add(Value::String((*k).into())))).collect();
        let values: Vec<Value> = params
            .iter()
            .map(|(_, p)| {
                Value::Uid(match p {
                    Param::Int(i) => w.add(Value::Integer((*i).into())),
                    Param::Ints(list) => {
                        let items: Vec<Value> =
                            list.iter().map(|i| Value::Uid(w.add(Value::Integer((*i).into())))).collect();
                        let class = w.class("NSArray");
                        let mut a = Dictionary::new();
                        a.insert("NS.objects".into(), Value::Array(items));
                        a.insert("$class".into(), Value::Uid(class));
                        w.add(Value::Dictionary(a))
                    }
                    Param::Point(x, y) => {
                        // as NSKeyedArchiver writes `+[NSValue valueWithCGPoint:]`
                        let text = w.add(Value::String(format!("{{{x}, {y}}}")));
                        let class = w.class("NSValue");
                        let mut v = Dictionary::new();
                        v.insert("NS.pointval".into(), Value::Uid(text));
                        v.insert("NS.special".into(), Value::Integer(1.into()));
                        v.insert("$class".into(), Value::Uid(class));
                        w.add(Value::Dictionary(v))
                    }
                })
            })
            .collect();
        let class = w.class("NSDictionary");
        let mut p = Dictionary::new();
        p.insert("NS.keys".into(), Value::Array(keys));
        p.insert("NS.objects".into(), Value::Array(values));
        p.insert("$class".into(), Value::Uid(class));
        w.add(Value::Dictionary(p))
    };
    d.insert("parameters".into(), Value::Uid(parameters));
    let class = w.class("AXPTranslatorRequest");
    d.insert("$class".into(), Value::Uid(class));
    w.objects[root.get() as usize] = Value::Dictionary(d);
    w.finish(root)
}

#[cfg(test)]
pub(crate) fn encode_attr_response(
    object: ObjectRef,
    error: i64,
    label: Option<&str>,
    children: &[ObjectRef],
) -> Vec<u8> {
    let mut w = Writer::new();
    let root = w.add(Value::Boolean(false));

    let encode_obj = |w: &mut Writer, o: ObjectRef| {
        let id = w.add(Value::Integer(o.id.into()));
        let class = w.class("AXPTranslationObject");
        let mut t = Dictionary::new();
        t.insert("$class".into(), Value::Uid(class));
        t.insert("isApplicationElement".into(), Value::Boolean(o.is_app));
        t.insert("objectID".into(), Value::Uid(id));
        t.insert("pid".into(), Value::Integer(o.pid.into()));
        w.add(Value::Dictionary(t))
    };

    let assoc = encode_obj(&mut w, object);
    let result_uid = if error != 0 {
        Uid::new(0)
    } else {
        let mut keys = Vec::new();
        let mut vals = Vec::new();
        if let Some(l) = label {
            keys.push(Value::Uid(w.add(Value::Integer((crate::tree::attr::LABEL as i64).into()))));
            vals.push(Value::Uid(w.add(Value::String(l.into()))));
        }
        if !children.is_empty() {
            let kids: Vec<Value> = children.iter().map(|c| Value::Uid(encode_obj(&mut w, *c))).collect();
            let arr_class = w.class("NSArray");
            let mut arr = Dictionary::new();
            arr.insert("NS.objects".into(), Value::Array(kids));
            arr.insert("$class".into(), Value::Uid(arr_class));
            let arr_uid = w.add(Value::Dictionary(arr));
            keys.push(Value::Uid(w.add(Value::Integer((crate::tree::attr::CHILDREN as i64).into()))));
            vals.push(Value::Uid(arr_uid));
        }
        let dict_class = w.class("NSDictionary");
        let mut dict = Dictionary::new();
        dict.insert("NS.keys".into(), Value::Array(keys));
        dict.insert("NS.objects".into(), Value::Array(vals));
        dict.insert("$class".into(), Value::Uid(dict_class));
        w.add(Value::Dictionary(dict))
    };

    let mut resp = Dictionary::new();
    resp.insert("associatedRequestType".into(), Value::Integer(crate::session::request::ATTRIBUTES.into()));
    resp.insert("notification".into(), Value::Integer(0i64.into()));
    resp.insert("error".into(), Value::Integer(error.into()));
    resp.insert("associatedTranslationObject".into(), Value::Uid(assoc));
    resp.insert("resultData".into(), Value::Uid(result_uid));
    let resp_class = w.class("AXPTranslatorResponse");
    resp.insert("$class".into(), Value::Uid(resp_class));
    w.objects[root.get() as usize] = Value::Dictionary(resp);
    w.finish(root)
}
