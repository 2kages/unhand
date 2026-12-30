//! DTX framing for remoteAXService: reading whole messages, writing method invocations and replies.
//!
//! `remoteAXService` sends hundreds of custom-archived accessibility frames per second and relies on raw wire
//! channel IDs plus 64-way coalesced batch writes (`session.rs`), so frames are read directly here without
//! `RemoteServerClient`'s channel-sign routing (where `idevice::dvt::message::Message::from_reader` negates
//! `wire_channel` via `wire_channel.wrapping_neg()` on even `conversation_index`) or redundant
//! `ns_keyed_archive` decoding. Invocations and replies reuse idevice's message types.

use std::borrow::Cow;
use std::sync::LazyLock;

use idevice::dvt::message::{Aux, AuxValue, Message, MessageHeader, PayloadHeader};
use plist::Value;
use tokio::io::{AsyncRead, AsyncReadExt};

use crate::archive::{self, Obj};

/// DTX message types (the first byte of the payload header)
pub const MSG_ACK: u8 = 0;
pub const MSG_INVOCATION: u8 = 2;
pub const MSG_RETURN_VALUE: u8 = 3;

/// One whole message, its fragments joined
#[derive(Debug, Clone)]
pub struct Frame {
    pub identifier: u32,
    pub conversation: u32,
    pub channel: i32,
    pub expects_reply: bool,
    pub msg_type: u8,
    /// The auxiliary arguments that are byte strings (archives), in order
    pub aux: Vec<Vec<u8>>,
    /// The payload proper: the selector of an invocation, the return value of a reply (both archived)
    pub data: Vec<u8>,
}

impl Frame {
    /// The selector of an invocation (borrowed directly from `self.data` on the common ASCII `bplist00` path)
    pub fn selector(&self) -> Option<Cow<'_, str>> {
        if self.msg_type != MSG_INVOCATION || self.data.is_empty() {
            return None;
        }
        archive::decode_root_string(&self.data)
    }

    /// The first auxiliary argument, unarchived (for `processDataFromRemoteDevice:` an NSData holding another
    /// archive)
    pub fn first_arg(&self) -> Option<Obj> {
        self.aux.first().and_then(|b| archive::decode(b).ok())
    }
}

/// The largest message accepted, its fragments joined (a big accessibility reply is a few MB)
pub const MAX_MESSAGE_BYTES: usize = 64 << 20;

/// Reads the next whole message
pub async fn read_frame<R: AsyncRead + Unpin>(reader: &mut R) -> std::io::Result<Frame> {
    read_frame_within(reader, MAX_MESSAGE_BYTES).await
}

/// Fragments one message may come in, at most: the phone's take a handful
const MAX_FRAGMENTS: usize = 4096;

async fn read_frame_within<R: AsyncRead + Unpin>(reader: &mut R, limit: usize) -> std::io::Result<Frame> {
    let mut payload = Vec::new();
    // headers read for this message: ones that carry nothing (a first fragment, an empty one) don't grow `payload`,
    // so the size limit alone never ends a stream of them
    let mut headers = 0usize;
    loop {
        headers += 1;
        if headers > MAX_FRAGMENTS {
            return Err(std::io::Error::new(std::io::ErrorKind::InvalidData, "DTX message in too many fragments"));
        }
        let mut h = [0u8; 32];
        reader.read_exact(&mut h).await?;
        let word = |i: usize| u32::from_le_bytes([h[i], h[i + 1], h[i + 2], h[i + 3]]);
        if word(0) != 0x1F3D_5B79 {
            return Err(std::io::Error::new(std::io::ErrorKind::InvalidData, "not a DTX message"));
        }
        let fragment = u16::from_le_bytes([h[8], h[9]]);
        let fragments = u16::from_le_bytes([h[10], h[11]]);
        if fragments == 0 {
            return Err(std::io::Error::new(std::io::ErrorKind::InvalidData, "invalid DTX frame: fragment_count is 0"));
        }
        if fragment >= fragments {
            return Err(std::io::Error::new(
                std::io::ErrorKind::InvalidData,
                format!("invalid DTX frame: fragment_id ({fragment}) >= fragment_count ({fragments})"),
            ));
        }
        // With several fragments the first one is the header alone
        if fragments > 1 && fragment == 0 {
            continue;
        }
        let len = word(12) as usize;
        // the whole message, all its fragments together, not each one: a header can claim anything
        if payload.len().saturating_add(len) > limit {
            return Err(std::io::Error::new(std::io::ErrorKind::InvalidData, "DTX message too large"));
        }
        // read as it comes instead of allocating what the header claims up front
        let read = (&mut *reader).take(len as u64).read_to_end(&mut payload).await?;
        if read < len {
            return Err(std::io::Error::new(std::io::ErrorKind::UnexpectedEof, "DTX message cut short"));
        }
        // `fragments > 0` and `fragment < fragments` are checked above, so `fragments - 1` cannot underflow.
        if fragment == fragments - 1 {
            return parse(word(16), word(20), word(24) as i32, word(28) == 1, &payload);
        }
    }
}

fn read_le_u32(buf: &[u8], pos: &mut usize) -> Option<u32> {
    let end = pos.checked_add(4)?;
    let bytes: [u8; 4] = buf.get(*pos..end)?.try_into().ok()?;
    *pos = end;
    Some(u32::from_le_bytes(bytes))
}

fn read_le_u64(buf: &[u8], pos: &mut usize) -> Option<u64> {
    let end = pos.checked_add(8)?;
    let bytes: [u8; 8] = buf.get(*pos..end)?.try_into().ok()?;
    *pos = end;
    Some(u64::from_le_bytes(bytes))
}

/// Parses one DTX auxiliary primitive in-place from `buf[*pos..]`, returning `Some(Some(slice))` for
/// `AuxValue::Array`, `Some(None)` for any other valid primitive, or `None` on malformed/truncated input.
/// Mirrors `idevice::dvt::message::Aux::parse_primitive` without copying the surrounding aux buffer.
fn parse_aux_primitive<'a>(buf: &'a [u8], pos: &mut usize) -> Option<Option<&'a [u8]>> {
    let raw_type = read_le_u32(buf, pos)?;
    match raw_type & 0xFF {
        0x01 => {
            let len = read_le_u32(buf, pos)? as usize;
            let end = pos.checked_add(len)?;
            let slice = buf.get(*pos..end)?;
            std::str::from_utf8(slice).ok()?;
            *pos = end;
            Some(None)
        }
        0x02 => {
            let len = read_le_u32(buf, pos)? as usize;
            let end = pos.checked_add(len)?;
            let slice = buf.get(*pos..end)?;
            *pos = end;
            Some(Some(slice))
        }
        0x03 => {
            let _ = read_le_u32(buf, pos)?;
            Some(None)
        }
        0x06 | 0x09 => {
            let _ = read_le_u64(buf, pos)?;
            Some(None)
        }
        0x0A => Some(None),
        _ => None,
    }
}

/// Extracts `AuxValue::Array` entries directly from `&p[16..aux_end]` without allocating an intermediate copy of the
/// entire auxiliary buffer. Mirrors `idevice::dvt::message::Aux::from_bytes` for both modern (`0xF0`) and legacy
/// wire layouts; returns `None` on malformed input so [`parse`] yields an empty `aux` vec just like `Aux::from_bytes`.
fn parse_aux_arrays(raw: &[u8]) -> Option<Vec<Vec<u8>>> {
    if raw.is_empty() {
        return Some(Vec::new());
    }
    if raw.len() < 16 {
        return None;
    }
    if raw[0] == 0xF0 {
        let mut pos = 8usize; // skip type_and_flags (4B) + unknown_flags (4B)
        let body_len = usize::try_from(read_le_u64(raw, &mut pos)?).ok()?;
        let body_end = 16usize.checked_add(body_len)?;
        let body = raw.get(..body_end)?;
        let mut arrays = Vec::new();
        while pos < body_end {
            let _key = parse_aux_primitive(body, &mut pos)?;
            if let Some(arr) = parse_aux_primitive(body, &mut pos)? {
                arrays.push(arr.to_vec());
            }
        }
        return Some(arrays);
    }
    let mut pos = 16usize; // skip 16-byte AuxHeader
    let mut arrays = Vec::new();
    while pos + 4 <= raw.len() {
        let aux_type = read_le_u32(raw, &mut pos)?;
        match aux_type {
            0x0a => {
                // PNULL separator — not a user value.
            }
            0x0f0 => {
                // Embedded PrimitiveDictionary block: u32 flags, u64 body_length, [body].
                let _flags = read_le_u32(raw, &mut pos)?;
                let body_len = usize::try_from(read_le_u64(raw, &mut pos)?).ok()?;
                let end = pos.checked_add(body_len)?;
                if end > raw.len() {
                    return None;
                }
                pos = end;
            }
            _ => {
                pos -= 4;
                if let Some(arr) = parse_aux_primitive(raw, &mut pos)? {
                    arrays.push(arr.to_vec());
                }
            }
        }
    }
    Some(arrays)
}

fn parse(identifier: u32, conversation: u32, channel: i32, expects_reply: bool, p: &[u8]) -> std::io::Result<Frame> {
    if p.len() < 16 {
        return Err(std::io::Error::new(
            std::io::ErrorKind::InvalidData,
            format!("DTX payload header shorter than 16 bytes ({} bytes)", p.len()),
        ));
    }
    let msg_type = p[0];
    let aux_len = u32::from_le_bytes([p[4], p[5], p[6], p[7]]) as usize;
    let total = u32::from_le_bytes([p[8], p[9], p[10], p[11]]) as usize;
    if total < aux_len {
        return Err(std::io::Error::new(
            std::io::ErrorKind::InvalidData,
            format!("invalid DTX payload header: total_length ({total}) < aux_length ({aux_len})"),
        ));
    }
    let payload_end = 16usize.checked_add(total).filter(|&end| end <= p.len()).ok_or_else(|| {
        std::io::Error::new(
            std::io::ErrorKind::InvalidData,
            format!("DTX payload total_length ({total}) exceeds frame body ({} bytes)", p.len() - 16),
        )
    })?;
    let aux_end = 16 + aux_len;
    let aux_out = if aux_len > 0 { parse_aux_arrays(&p[16..aux_end]).unwrap_or_default() } else { Vec::new() };
    Ok(Frame {
        identifier,
        conversation,
        channel,
        expects_reply,
        msg_type,
        aux: aux_out,
        data: p[aux_end..payload_end].to_vec(),
    })
}

/// Pre-encoded NSKeyedArchive payload for the hot-path selector `"processDataFromHost:"`, derived once from
/// `idevice`'s `Message::serialize` so every walk/request invocation avoids re-archiving the same selector string.
static PROCESS_DATA_FROM_HOST_SELECTOR: LazyLock<Vec<u8>> = LazyLock::new(|| {
    let raw = Message::new(
        MessageHeader::new(0, 1, 0, 0, 0, false),
        PayloadHeader::method_invocation(),
        None,
        Some(Value::String("processDataFromHost:".into())),
    )
    .serialize();
    // 32-byte MessageHeader + 16-byte PayloadHeader; aux is empty so the trailing bytes are the archived selector.
    debug_assert!(raw.len() >= 48);
    raw[48..].to_vec()
});

/// A method invocation on the global channel; `args` are archives
pub fn invocation(identifier: u32, selector: &str, args: Vec<Vec<u8>>, expects_reply: bool) -> Vec<u8> {
    let aux = (!args.is_empty()).then(|| Aux::from_values(args.into_iter().map(AuxValue::Array).collect()));
    Message::new(
        MessageHeader::new(0, 1, identifier, 0, 0, expects_reply),
        PayloadHeader::method_invocation(),
        aux,
        Some(Value::String(selector.into())),
    )
    .serialize()
}

/// Appends a fire-and-forget `processDataFromHost:` invocation carrying one archived `NSData` argument whose length is
/// known up front (`arg_len`), writing the argument bytes directly into `out` via `write_arg` with zero intermediate
/// buffer allocation. Wire output is byte-for-byte identical to
/// `invocation(identifier, "processDataFromHost:", vec![arg_bytes], false)`.
pub(crate) fn push_host_data_invocation_with(
    out: &mut Vec<u8>,
    identifier: u32,
    arg_len: usize,
    write_arg: impl FnOnce(&mut Vec<u8>),
) {
    let selector = PROCESS_DATA_FROM_HOST_SELECTOR.as_slice();
    // Single AuxValue::Array entry: 4B PNULL marker (0x0a) + 4B Array type (0x02) + 4B len + arg bytes.
    let values_len = 12usize.checked_add(arg_len).expect("DTX aux values length overflow");
    // AuxHeader (16 bytes): buffer_size (496) + 0 + values_len + 0.
    let aux_len = 16usize.checked_add(values_len).expect("DTX aux length overflow");
    let total_len = aux_len.checked_add(selector.len()).expect("DTX payload length overflow");
    let msg_len = 16usize.checked_add(total_len).expect("DTX message length overflow");

    let values_len_u32 = u32::try_from(values_len).expect("DTX aux values length exceeds u32");
    let aux_len_u32 = u32::try_from(aux_len).expect("DTX aux length exceeds u32");
    let total_len_u32 = u32::try_from(total_len).expect("DTX payload length exceeds u32");
    let msg_len_u32 = u32::try_from(msg_len).expect("DTX message length exceeds u32");
    let arg_len_u32 = u32::try_from(arg_len).expect("DTX aux arg length exceeds u32");

    out.reserve(32 + msg_len);
    // MessageHeader (32 bytes)
    out.extend_from_slice(&0x1F3D_5B79_u32.to_le_bytes());
    out.extend_from_slice(&32_u32.to_le_bytes());
    out.extend_from_slice(&0_u16.to_le_bytes()); // fragment_id
    out.extend_from_slice(&1_u16.to_le_bytes()); // fragment_count
    out.extend_from_slice(&msg_len_u32.to_le_bytes());
    out.extend_from_slice(&identifier.to_le_bytes());
    out.extend_from_slice(&0_u32.to_le_bytes()); // conversation_index
    out.extend_from_slice(&0_i32.to_le_bytes()); // channel
    out.extend_from_slice(&0_u32.to_le_bytes()); // expects_reply = false
    // PayloadHeader (16 bytes)
    out.extend_from_slice(&[MSG_INVOCATION, 0, 0, 0]);
    out.extend_from_slice(&aux_len_u32.to_le_bytes());
    out.extend_from_slice(&total_len_u32.to_le_bytes());
    out.extend_from_slice(&0_u32.to_le_bytes()); // flags
    // AuxHeader (16 bytes) + single AuxValue::Array
    out.extend_from_slice(&496_u32.to_le_bytes());
    out.extend_from_slice(&0_u32.to_le_bytes());
    out.extend_from_slice(&values_len_u32.to_le_bytes());
    out.extend_from_slice(&0_u32.to_le_bytes());
    out.extend_from_slice(&0x0a_u32.to_le_bytes());
    out.extend_from_slice(&0x02_u32.to_le_bytes());
    out.extend_from_slice(&arg_len_u32.to_le_bytes());
    let arg_start = out.len();
    write_arg(out);
    assert_eq!(out.len() - arg_start, arg_len, "DTX aux arg writer emitted unexpected byte count");
    // Archived selector payload
    out.extend_from_slice(selector);
}

/// Appends a fire-and-forget `processDataFromHost:` invocation carrying one archived `NSData` argument directly into
/// `out`, reusing [`PROCESS_DATA_FROM_HOST_SELECTOR`] to avoid per-request selector archiving and temporary frame
/// allocations during pipelined tree walks. Wire output is byte-for-byte identical to
/// `invocation(identifier, "processDataFromHost:", vec![arg.to_vec()], false)`.
pub(crate) fn push_host_data_invocation(out: &mut Vec<u8>, identifier: u32, arg: &[u8]) {
    push_host_data_invocation_with(out, identifier, arg.len(), |buf| buf.extend_from_slice(arg));
}

/// The reply to a message that wants one: an empty acknowledgement, or a return value
pub fn reply(to: &Frame, value: Option<Value>) -> Vec<u8> {
    let returns = value.is_some();
    let mut bytes = Message::new(
        MessageHeader::new(0, 1, to.identifier, to.conversation.wrapping_add(1), to.channel, false),
        PayloadHeader::new(),
        None,
        value,
    )
    .serialize();
    if returns {
        // the payload header, which starts with the message type, follows the 32-byte message header
        bytes[32] = MSG_RETURN_VALUE;
    }
    bytes
}
