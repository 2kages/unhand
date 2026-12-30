//! What the Rust code says to the phone's screen reader and makes of its answers, for the tests of the Swift port
//! (`ios/PhoneCore`, `PhoneAX`). The phone is made up; no real one is asked.
//!
//!     cargo run --example vectors_phoneax > ../PhoneCore/Tests/PhoneAXTests/Vectors/ax.json

use std::{collections::{HashMap, HashSet}, time::Duration};

use ictl_ax::{
    Element, Obj, ObjectRef, Session,
    archive::{self, Param},
    dtx::{self, Frame},
    node,
    tree::{self, attr, trait_bit as bit},
};
use idevice::dvt::message::{Aux, AuxValue};
use plist::{Dictionary, Uid, Value};
use serde_json::{Value as Json, json};
use tokio::io::{AsyncReadExt, AsyncWriteExt, DuplexStream, duplex};

fn hex(b: &[u8]) -> String {
    b.iter().map(|b| format!("{b:02x}")).collect()
}

/// A value on one line, the same in the Swift tests. Real numbers as their bits.
fn told(o: &Obj) -> String {
    let real = |f: &f64| format!("{:x}", f.to_bits());
    let list = |v: Vec<String>| v.join(",");
    match o {
        Obj::Null => "null".into(),
        Obj::Bool(b) => b.to_string(),
        Obj::Int(i) => format!("i{i}"),
        Obj::Real(f) => format!("r{}", real(f)),
        Obj::Str(s) => format!("s{}:{s}", s.len()),
        Obj::Data(d) => format!("d{}", hex(d)),
        Obj::Array(a) => format!("[{}]", list(a.iter().map(told).collect())),
        Obj::Dict(d) => format!("{{{}}}", list(d.iter().map(|(k, v)| format!("{}={}", told(k), told(v))).collect())),
        Obj::Rect(x, y, w, h) => format!("rect({})", list([x, y, w, h].map(real).to_vec())),
        Obj::Point(x, y) => format!("point({})", list([x, y].map(real).to_vec())),
        Obj::Object { class, fields } => format!("{class}({})", list(fields.iter().map(|(k, v)| format!("{k}={}", told(v))).collect())),
    }
}

fn named(o: &Option<ObjectRef>) -> String {
    o.map_or("nil".into(), |o| format!("{}/{}/{}", o.pid, o.id, o.is_app))
}

fn frame(f: Option<node::Frame>) -> String {
    f.map_or("nil".into(), |f| [f.0, f.1, f.2, f.3].map(|v| format!("{:x}", v.to_bits())).join(","))
}

/// An element on one line.
fn line(e: &Element) -> String {
    let texts = [&e.label, &e.value, &e.placeholder, &e.identifier, &e.selected_text].map(|s| format!("{}:{s}", s.len())).join("|");
    let flags = [e.is_element, e.enabled, e.selected, e.focused, e.visible, e.remote].map(|b| if b { '1' } else { '0' }).iter().collect::<String>();
    format!(
        "{} p{} d{} {} t{} x{} {flags} f{} a{} r{} u[{}] {texts}",
        named(&e.object), e.parent.map_or("nil".into(), |p| p.to_string()), e.depth, node::kind(e), e.traits, e.xc_type, frame(e.frame),
        e.activation.map_or("nil".into(), |p| format!("{:x},{:x}", p.0.to_bits(), p.1.to_bits())),
        e.selected_range.map_or("nil".into(), |r| format!("{}+{}", r.0, r.1)), e.user_input_labels.join(";"),
    )
}

/// An archive as the phone makes them.
struct Phone {
    objects: Vec<Value>,
    classes: HashMap<String, Uid>,
}

fn dict(entries: Vec<(&str, Value)>) -> Value {
    Value::Dictionary(entries.into_iter().map(|(k, v)| (k.to_owned(), v)).collect::<Dictionary>())
}

fn file(top: Value, objects: Vec<Value>) -> Value {
    dict(vec![("$version", 100_000.into()), ("$archiver", "NSKeyedArchiver".into()), ("$top", top), ("$objects", Value::Array(objects))])
}

fn binary(v: &Value) -> Vec<u8> {
    let mut out = Vec::new();
    v.to_writer_binary(&mut out).unwrap();
    out
}

impl Phone {
    fn new() -> Self {
        Self { objects: vec!["$null".into()], classes: HashMap::new() }
    }
    fn add(&mut self, v: impl Into<Value>) -> Value {
        self.objects.push(v.into());
        Value::Uid(Uid::new(self.objects.len() as u64 - 1))
    }
    fn class(&mut self, name: &str) -> Value {
        if let Some(u) = self.classes.get(name) {
            return Value::Uid(*u);
        }
        let v = self.add(dict(vec![("$classname", name.into()), ("$classes", Value::Array(vec![name.into(), "NSObject".into()]))]));
        self.classes.insert(name.into(), *v.as_uid().unwrap());
        v
    }
    fn instance(&mut self, class: &str, mut fields: Vec<(&str, Value)>) -> Value {
        let class = self.class(class);
        fields.push(("$class", class));
        self.add(dict(fields))
    }
    fn element(&mut self, o: ObjectRef) -> Value {
        let id = self.add(o.id);
        self.instance("AXPTranslationObject", vec![("pid", o.pid.into()), ("objectID", id), ("isApplicationElement", o.is_app.into()), ("rawElementData", Value::Uid(Uid::new(0)))])
    }
    fn list(&mut self, items: Vec<Value>) -> Value {
        self.instance("NSArray", vec![("NS.objects", Value::Array(items))])
    }
    fn table(&mut self, entries: Vec<(Value, Value)>) -> Value {
        let (keys, values) = entries.into_iter().unzip();
        self.instance("NSDictionary", vec![("NS.keys", Value::Array(keys)), ("NS.objects", Value::Array(values))])
    }
    fn done(self, root: Value) -> Vec<u8> {
        binary(&file(dict(vec![("root", root)]), self.objects))
    }
    /// An answer (`AXPTranslatorResponse`).
    fn answer(mut self, kind: i64, error: i64, about: Option<ObjectRef>, result: Option<Value>) -> Vec<u8> {
        let null = Value::Uid(Uid::new(0));
        let about = about.map_or(null.clone(), |o| self.element(o));
        let root = self.instance("AXPTranslatorResponse", vec![
            ("associatedRequestType", kind.into()), ("notification", 0.into()), ("error", error.into()),
            ("associatedTranslationObject", about), ("resultData", result.unwrap_or(null)),
        ]);
        self.done(root)
    }
}

/// An element of the made-up phone.
#[derive(Clone, Default)]
struct Thing {
    label: &'static str,
    value: &'static str,
    id: &'static str,
    kind: i64,
    traits: u64,
    at: (f64, f64, f64, f64),
    children: Vec<u64>,
    /// Children that it has only in VoiceOver's order.
    beside: Vec<u64>,
    pid: i64,
}

type World = HashMap<u64, Thing>;

fn world() -> World {
    let mut all = World::new();
    let mut add = |id: u64, t: Thing| all.insert(id, Thing { pid: if t.pid == 0 { 512 } else { t.pid }, ..t });
    // The app. The page comes first: what is asked in between then goes out in the same order each time.
    let rows: Vec<u64> = (100..125).collect();
    add(1, Thing { label: "Cài đặt 😀", kind: 2, at: (0.0, 0.0, 430.0, 932.0), children: [vec![2, 3, 6], rows.clone(), vec![4, 5]].concat(), ..Default::default() });
    add(2, Thing { label: "Page", kind: 58, at: (0.0, 100.0, 430.0, 300.0), beside: vec![20, 21], ..Default::default() });
    add(20, Thing { label: "Example Domain", kind: 48, traits: bit::HEADER | bit::STATIC_TEXT, at: (24.0, 116.66666666666667, 200.5, 20.0), pid: 900, ..Default::default() });
    add(21, Thing { label: "More", kind: 42, traits: bit::LINK, at: (24.0, 150.0, 64.5, 20.0), pid: 900, ..Default::default() });
    add(3, Thing { kind: 40, label: "Wi-Fi", value: "1", id: "wifi", traits: bit::SWITCH | bit::BUTTON, at: (20.0, 420.0, 390.0, 44.0), ..Default::default() });
    // The keyboard, drawn by another process.
    add(4, Thing { kind: 1, traits: bit::REMOTE_HOST, at: (0.0, 600.0, 430.0, 332.0), children: vec![40, 41, 42], ..Default::default() });
    add(40, Thing { label: "q", kind: 20, traits: bit::KEYBOARD_KEY, at: (3.0, 8.0, 37.0, 54.0), pid: 700, ..Default::default() });
    add(41, Thing { label: "dấu cách", id: "space", kind: 20, at: (100.0, 170.0, 200.0, 46.0), pid: 700, ..Default::default() });
    add(42, Thing { label: "tìm", id: "Search", kind: 20, at: (310.0, 170.0, 110.0, 46.0), pid: 700, ..Default::default() });
    add(6, Thing { kind: 49, id: "StandardInputView;value:144", traits: bit::TEXT_FIELD | bit::IS_EDITING, at: (20.0, 470.0, 390.0, 40.0), ..Default::default() });
    for (i, id) in rows.into_iter().enumerate() {
        let traits = [bit::BUTTON, bit::BUTTON | bit::SELECTED, bit::BUTTON | bit::TAB_BUTTON, bit::BUTTON | bit::NOT_ENABLED, bit::BACK][i % 5];
        add(id, Thing { label: "Row", kind: 9, traits, at: (20.0, 500.0 + i as f64 * 1.5, 390.0, 44.0), ..Default::default() });
    }
    // The system over it. 5 is gone by the time it is asked about.
    add(0xF000_0000_0000_0001, Thing { label: " ", kind: 2, children: vec![1001, 1002], pid: 39, at: (0.0, 0.0, 430.0, 932.0), ..Default::default() });
    add(1001, Thing { label: "Status", kind: 25, traits: bit::STATUS_BAR, children: vec![1003], pid: 39, ..Default::default() });
    add(1002, Thing { label: "Allow", kind: 9, traits: bit::BUTTON, pid: 39, at: (71.0, 501.0, 140.0, 49.0), ..Default::default() });
    all
}

fn object(world: &World, id: u64) -> ObjectRef {
    ObjectRef { pid: world.get(&id).map_or(512, |t| t.pid), id, is_app: matches!(id, 1 | 0xF000_0000_0000_0001) }
}

fn attributes(world: &World, asked: &[i64], o: ObjectRef, gone: bool) -> Vec<u8> {
    let mut phone = Phone::new();
    let Some(thing) = world.get(&o.id) else { return phone.answer(5, -25202, Some(o), None) };
    let mut entries = Vec::new();
    for a in asked {
        let list = |phone: &mut Phone, ids: &[u64]| {
            let items = ids.iter().filter(|id| !gone || world.contains_key(id)).map(|id| phone.element(object(world, *id))).collect();
            phone.list(items)
        };
        let value = match *a as i128 {
            attr::CHILDREN => list(&mut phone, &thing.children),
            attr::NAVIGATION_ORDER => list(&mut phone, if thing.beside.is_empty() { &thing.children } else { &thing.beside }),
            attr::LABEL => phone.add(thing.label),
            attr::RAW_VALUE if !thing.value.is_empty() => phone.add(thing.value),
            attr::IDENTIFIER if !thing.id.is_empty() => phone.add(thing.id),
            attr::AUTOMATION_TYPE => phone.add(thing.kind),
            attr::TRAITS => phone.add(thing.traits),
            attr::FRAME => {
                let (x, y, w, h) = thing.at;
                let text = phone.add(format!("{{{{{x}, {y}}}, {{{w}, {h}}}}}"));
                phone.instance("NSValue", vec![("NS.rectval", text), ("NS.special", 3.into())])
            }
            attr::ACTIVATION_POINT => {
                let text = phone.add(format!("{{{}, {}}}", thing.at.0 + thing.at.2 / 2.0, thing.at.1 + thing.at.3 / 2.0));
                phone.instance("NSValue", vec![("NS.pointval", text), ("NS.special", 1.into())])
            }
            _ => Value::Uid(Uid::new(0)),
        };
        entries.push((phone.add(*a), value));
    }
    let table = phone.table(entries);
    phone.answer(5, 0, Some(o), Some(table))
}

/// The phone's end of the recorded session. Every message goes into `log` as it passes: "ours" from the Rust code, "phones".
async fn serve(mut line: DuplexStream, world: World) -> Vec<Json> {
    let mut log = Vec::new();
    let mut root_reads = 0;
    let mut hits = 0;
    let mut next = 100;
    async fn read(line: &mut DuplexStream, log: &mut Vec<Json>) -> Option<Frame> {
        let mut all = vec![0; 32];
        line.read_exact(&mut all).await.ok()?;
        let length = u32::from_le_bytes(all[12..16].try_into().unwrap()) as usize;
        all.resize(32 + length, 0);
        line.read_exact(&mut all[32..]).await.ok()?;
        log.push(json!({"ours": hex(&all)}));
        dtx::read_frame(&mut &all[..]).await.ok()
    }
    async fn write(line: &mut DuplexStream, log: &mut Vec<Json>, bytes: Vec<u8>) {
        log.push(json!({"phones": hex(&bytes)}));
        line.write_all(&bytes).await.unwrap();
    }
    while let Some(f) = read(&mut line, &mut log).await {
        match f.selector().as_deref() {
            Some("deviceAPIVersion") => {
                write(&mut line, &mut log, dtx::invocation(1, "hostAPIVersion", vec![], true)).await;
                read(&mut line, &mut log).await;
                write(&mut line, &mut log, dtx::reply(&f, Some(Value::Integer(7.into())))).await;
            }
            Some("processDataFromHost:") => {
                let Some(Obj::Data(inner)) = f.first_arg() else { panic!("no request") };
                let r = archive::decode(&inner).unwrap();
                let kind = r.field("requestType").and_then(Obj::as_int).unwrap();
                let parameters = r.field("parameters").unwrap();
                let mut phone = Phone::new();
                let body = match kind {
                    4 => {
                        // A tree nobody asked for comes first.
                        let mut push = Phone::new();
                        let (key, list) = (push.add("treeDump"), push.list(vec![]));
                        let table = push.table(vec![(key, list)]);
                        let push = push.answer(11, 0, None, Some(table));
                        write(&mut line, &mut log, dtx::invocation(2, "processDataFromRemoteDevice:", vec![archive::encode_data(&push)], true)).await;
                        read(&mut line, &mut log).await;
                        let app = phone.element(object(&world, 1));
                        phone.answer(4, 0, None, Some(app))
                    }
                    1 => {
                        assert_eq!(parameters.field("pid"), Some(&Obj::Int(39)));
                        let board = phone.element(object(&world, 0xF000_0000_0000_0001));
                        phone.answer(1, 0, None, Some(board))
                    }
                    5 => {
                        let t = r.field("translation").unwrap();
                        let number = |name| t.field(name).and_then(Obj::as_int).unwrap();
                        let o = ObjectRef { pid: number("pid") as i64, id: number("objectID") as u64, is_app: t.field("isApplicationElement").and_then(Obj::as_bool).unwrap() };
                        let asked: Vec<i64> = parameters.field("attributes").and_then(Obj::as_array).unwrap().iter().map(|a| a.as_int().unwrap() as i64).collect();
                        root_reads += usize::from(o.id == 1);
                        attributes(&world, &asked, o, root_reads > 1)
                    }
                    6 => {
                        hits += 1;
                        if hits == 1 {
                            let found = phone.element(object(&world, 3));
                            phone.answer(6, 0, None, Some(found))
                        } else {
                            phone.answer(6, 8, None, None)
                        }
                    }
                    _ => panic!("request {kind}"),
                };
                next += 1;
                write(&mut line, &mut log, dtx::invocation(next, "processDataFromRemoteDevice:", vec![archive::encode_data(&body)], false)).await;
            }
            _ => {}
        }
    }
    log
}

async fn session() -> Json {
    let (ours, theirs) = duplex(1 << 20);
    let phone = tokio::spawn(serve(theirs, world()));
    let s = Session::connect(ours, Duration::from_secs(4)).await.unwrap();
    let time = Duration::from_secs(5);
    let walked = |(els, cut): (Vec<Element>, Option<ictl_ax::WalkCutoff>)| {
        let places = node::place(&els, &HashSet::from([700]), &HashSet::from([900]));
        json!({
            "elements": els.iter().map(line).collect::<Vec<_>>(), "places": places.into_iter().map(frame).collect::<Vec<_>>(),
            "cut": cut.map(|c| format!("{c:?}")),
        })
    };
    let front = s.frontmost_app_within(time).await.unwrap();
    let app = walked(s.walk_report(front, 400, time, 0).await.unwrap());
    let few = walked(s.walk_report(front, 5, time, 0).await.unwrap());
    let board = s.app_object_within(39, time).await.unwrap();
    let over = walked(s.walk_report(board, 80, time, bit::STATUS_BAR).await.unwrap());
    let wanted = [attr::FRAME, attr::LABEL, attr::PLACEHOLDER, attr::ACTIVATION_POINT, attr::TRAITS, attr::AUTOMATION_TYPE].map(|a| a as i64);
    let one = s.element_attrs_within(object(&world(), 3), &wanted, time).await.unwrap();
    let hit = s.element_at_within(215.0, 442.5, Some(1), time).await.unwrap();
    let miss = s.element_at_within(0.1, 1e-5, None, time).await.unwrap();
    let keys = s.keyboard_keys_within(front, time).await.unwrap();
    s.close().await;
    drop(s);
    let results = json!({
        "front": named(&Some(front)), "app": app, "few": few, "board": named(&Some(board)), "over": over, "one": one.as_ref().map(line),
        "hit": named(&hit), "miss": named(&miss), "space": keys.space.unwrap().label, "submit": keys.submit.unwrap().label,
    });
    json!({"log": phone.await.unwrap(), "results": results})
}

fn requests() -> Vec<Json> {
    let mut all = Vec::new();
    let mut add = |id: u32, kind: i64, o: Option<ObjectRef>, params: Vec<(&str, Param)>| {
        let about = params.iter().map(|(k, p)| json!([k, match p {
            Param::Int(i) => json!({"int": i}),
            Param::Ints(l) => json!({"ints": l}),
            Param::Point(x, y) => json!({"point": [x, y]}),
        }])).collect::<Vec<_>>();
        let body = archive::encode_data(&archive::encode_request(kind, 0, o, &params, 2));
        all.push(json!({
            "id": id, "type": kind, "object": o.map(|o| json!({"pid": o.pid, "id": o.id.to_string(), "app": o.is_app})), "params": about,
            "hex": hex(&dtx::invocation(id, "processDataFromHost:", vec![body], false)),
        }));
    };
    add(4, 4, None, vec![]);
    add(5, 1, None, vec![("pid", Param::Int(39))]);
    for (x, y) in [(44.0, 48.5), (0.1, 1e-5), (-3.0, 116.66666666666667), (1e6, 0.0)] {
        add(6, 6, None, vec![("point", Param::Point(x, y)), ("displayId", Param::Int(2))]);
    }
    let many: Vec<i64> = (0..300).collect();
    for list in [&attr::WALK[..], &attr::TYPING_FIELD, &attr::KEYBOARD_KEY, &[9], &[], &many] {
        for pid in [0, 1, -1, 39, 70_000, i64::from(i32::MAX), i64::MIN, i64::MAX] {
            for id in [0, 1, 39, 300, u64::from(u32::MAX), i64::MAX as u64, i64::MAX as u64 + 1, u64::MAX] {
                if list.len() > 50 && (pid != 39 || id != 300) { continue }
                add(u32::MAX, 5, Some(ObjectRef { pid, id, is_app: id.wrapping_add(pid as u64) % 2 == 1 }), vec![("attributes", Param::Ints(list.to_vec()))]);
            }
        }
    }
    // not in the way walks ask
    let o = ObjectRef { pid: 39, id: u64::MAX - 5, is_app: true };
    add(7, 5, Some(o), vec![("attributes", Param::Ints(vec![8, 21])), ("pid", Param::Int(39))]);
    add(8, 99, Some(ObjectRef { pid: 5, id: 5, is_app: false }), vec![]);
    all
}

fn archives() -> Vec<Json> {
    let mut all: Vec<Vec<u8>> = Vec::new();
    let world = world();
    for id in [1, 2, 3, 4, 5, 6, 40, 101, 102] {
        all.push(attributes(&world, &[attr::WALK.to_vec(), vec![attr::NAVIGATION_ORDER as i64, attr::ACTIVATION_POINT as i64]].concat(), object(&world, id), false));
    }
    // Every kind of value and class there is.
    let mut p = Phone::new();
    let (text, bytes, x) = (p.add("mềm 键 😀"), p.add(Value::Data(vec![7; 300])), p.add("x"));
    let mut kinds: Vec<Value> = vec![
        true.into(), false.into(), 0.into(), 255.into(), 256.into(), 65_536.into(), 4_294_967_296_i64.into(), (-1).into(), i64::MIN.into(), u64::MAX.into(),
        1.5.into(), (-0.0).into(), f64::MAX.into(), "".into(), "exactly15chars!".into(), Value::Date(std::time::UNIX_EPOCH.into()), Value::Data(vec![]),
    ].into_iter().map(|v: Value| p.add(v)).collect();
    for (class, key, value) in [
        ("NSString", "NS.string", &text), ("NSMutableString", "NS.string", &x), ("NSAttributedString", "NSString", &x), ("NSData", "NS.data", &bytes),
        ("NSMutableData", "NS.data", &bytes), ("NSValue", "NS.rectval", &x), ("Other", "field", &text),
    ] {
        kinds.push(p.instance(class, vec![(key, value.clone())]));
        kinds.push(p.instance(class, vec![]));
    }
    for class in ["NSArray", "NSMutableArray", "NSSet", "NSMutableSet", "NSOrderedSet", "NSMutableOrderedSet"] {
        kinds.push(p.instance(class, vec![("NS.objects", Value::Array(vec![x.clone(), Value::Uid(Uid::new(0)), Value::Uid(Uid::new(99_999)), "inline".into()]))]));
    }
    kinds.push(p.instance("NSValue", vec![("NS.rangeval.location", 3.into()), ("NS.rangeval.length", 4.into()), ("NS.special", 4.into())]));
    kinds.push(p.add(dict(vec![("no class", 1.into())])));
    kinds.push(p.add(dict(vec![("$class", x.clone()), ("phím", 1.into())])));
    // itself, among others
    let own = Value::Uid(Uid::new(p.objects.len() as u64 + 1));
    kinds.push(p.instance("NSArray", vec![("NS.objects", Value::Array(vec![own, x]))]));
    let root = p.list(kinds);
    all.push(p.done(root));
    // More than 256 objects, more than 64 KiB.
    let mut p = Phone::new();
    let mut items = vec![p.add(Value::Data(vec![0x5a; 70_000]))];
    items.extend((0..400).map(|i| p.add(format!("item {i}"))));
    let root = p.list(items);
    all.push(p.done(root));
    // The outermost object under another name, or in place.
    all.push(binary(&file(dict(vec![("other", Value::Uid(Uid::new(1)))]), vec!["$null".into(), "only".into()])));
    all.push(binary(&file(dict(vec![("root", "in place".into())]), vec!["$null".into()])));
    // As XML.
    let mut xml = Vec::new();
    file(dict(vec![("root", Value::Data(vec![1, 2, 3]))]), vec!["$null".into()]).to_writer_xml(&mut xml).unwrap();
    all.push(xml);
    // Deeper than any real one.
    let mut p = Phone::new();
    let mut inner = p.add("end");
    for _ in 0..300 {
        inner = p.list(vec![inner]);
    }
    all.push(p.done(inner));
    // Built to blow up, and other garbage.
    let mut p = Phone::new();
    let mut inner = p.add("end");
    for _ in 0..60 {
        inner = p.list(vec![inner.clone(), inner]);
    }
    let bomb = p.done(inner);
    all.push(bomb.clone());
    all.push(bomb[..bomb.len() - 1].to_vec());
    all.push(binary(&dict(vec![("$objects", 1.into()), ("$top", dict(vec![("root", "x".into())]))])));
    all.push(binary(&dict(vec![("$objects", Value::Array(vec![]))])));
    all.push(b"bplist00".to_vec());
    all.push(vec![]);
    all.iter().map(|b| json!({"hex": hex(b), "told": archive::decode(b).ok().map(|o| told(&o))})).collect()
}

/// Arguments of a message, well formed and not, and what of them are byte strings; none if they are refused.
async fn arguments() -> Vec<Json> {
    let word = |v: u32| v.to_le_bytes().to_vec();
    let bytes = |kind: u32, b: &[u8]| [word(kind), word(b.len() as u32), b.to_vec()].concat();
    let long = |kind: u32, v: u64| [word(kind), v.to_le_bytes().to_vec()].concat();
    let flat = |parts: &[Vec<u8>]| [vec![0, 1, 0, 0], vec![0; 12], parts.concat()].concat();
    let pairs = |length: u64, parts: &[Vec<u8>]| [word(0xf0), word(0), length.to_le_bytes().to_vec(), parts.concat()].concat();
    let whole = |parts: &[Vec<u8>]| pairs(parts.concat().len() as u64, parts);
    let own = Aux::from_values(vec![
        AuxValue::Array(b"first".to_vec()), AuxValue::String("text".into()), AuxValue::U32(7), AuxValue::I64(-9), AuxValue::Double(1.25),
        AuxValue::Array(vec![]), AuxValue::Array(b"second".to_vec()),
    ]).serialize();
    let block = |length: u64, b: &[u8]| [word(0xf0), word(0), length.to_le_bytes().to_vec(), b.to_vec()].concat();
    let cases = [
        vec![], own, flat(&[]), vec![0], vec![0; 15], vec![0xf0], vec![0xf0; 15],
        flat(&[word(0x0a), bytes(2, b"alpha"), block(6, &[1, 2, 3, 4, 5, 6]), bytes(0x201, b"text"), word(0x10a), [word(3), word(1)].concat(), long(6, 5), long(9, 5), bytes(0x102, b"beta"), vec![1, 2, 3]]),
        whole(&[]),
        [whole(&[word(0x0a), bytes(2, b"one"), bytes(2, b"a key"), [word(3), word(9)].concat(), bytes(1, b"k"), long(6, 7), long(9, 1), bytes(2, b"two")]), vec![0xff; 8]].concat(),
        flat(&[bytes(2, b"before"), bytes(1, &[0xff, 0xfe])]), flat(&[word(2), word(10), b"short".to_vec()]), flat(&[bytes(2, b"before"), word(0x77)]),
        flat(&[word(0x1f0)]), flat(&[block(100, &[])]), flat(&[block(u64::MAX - 100, &[])]), pairs(99, &[word(0)]), pairs(u64::MAX - 100, &[]),
        whole(&[word(0x0a)]), pairs(14, &[word(0x0a), word(2), word(6), b"abcdef".to_vec()]),
    ];
    let mut all = Vec::new();
    for raw in cases {
        let payload = [word(2), word(raw.len() as u32), word(raw.len() as u32), word(0), raw.clone()].concat();
        let message = [word(0x1F3D_5B79), word(32), word(1 << 16), word(payload.len() as u32), vec![0; 16], payload].concat();
        let read = dtx::read_frame(&mut &message[..]).await.unwrap();
        all.push(json!({"hex": hex(&raw), "arrays": read.aux.iter().map(|b| hex(b)).collect::<Vec<_>>()}));
    }
    all
}

fn messages() -> Json {
    let asked = |channel, conversation| Frame { identifier: 7, conversation, channel, expects_reply: true, msg_type: 2, aux: vec![], data: vec![] };
    json!({
        "able": hex(&dtx::invocation(1, "_notifyOfPublishedCapabilities:", vec![archive::encode_int_dict(&[("com.apple.private.DTXBlockCompression", 0), ("com.apple.private.DTXConnection", 1)])], false)),
        "version": hex(&dtx::invocation(2, "deviceAPIVersion", vec![], true)),
        "need": hex(&dtx::invocation(3, "clientNeedsAccessibility:", vec![archive::encode_scalar(true.into())], false)),
        "stop": hex(&dtx::invocation(4, "clientNeedsAccessibility:", vec![archive::encode_scalar(false.into())], false)),
        "two": hex(&dtx::invocation(9, "phím:", vec![archive::encode_data(&[7; 5000]), archive::encode_scalar("ü".into())], true)),
        "ack": hex(&dtx::reply(&asked(2, 0), None)),
        "answer": hex(&dtx::reply(&asked(-1, u32::MAX), Some(7.into()))),
    })
}

/// Elements from attributes that seldom come, or come odd.
fn elements() -> Vec<Json> {
    let range = |l: i128, n: i128| Obj::Object { class: "NSValue".into(), fields: vec![("NS.rangeval.location".into(), Obj::Int(l)), ("NS.rangeval.length".into(), Obj::Int(n))] };
    let s = |t: &str| Obj::Str(t.into());
    let mut all: Vec<Vec<(i128, Obj)>> = vec![vec![], vec![(attr::IS_ELEMENT, Obj::Bool(true)), (attr::IS_REMOTE, Obj::Int(1)), (attr::VISIBLE, Obj::Bool(false))]];
    for v in [Obj::Null, Obj::Bool(true), Obj::Int(-5), Obj::Real(1.0), Obj::Real(-0.0), Obj::Real(0.25), Obj::Real(1.5e-7), Obj::Real(1e21), Obj::Real(f64::NAN), s(""), s("text"), Obj::Array(vec![])] {
        all.push(vec![(attr::RAW_VALUE, v.clone()), (attr::ATTRIBUTED_LABEL, v.clone()), (attr::TRAITS, Obj::Int(9))]);
        all.push(vec![(attr::VALUE, v.clone()), (attr::RAW_VALUE, s("raw")), (attr::LABEL, s("")), (attr::ENABLED, v.clone()), (attr::FOCUSED, v.clone()), (attr::SELECTED, v.clone()), (attr::TRAITS, v)]);
    }
    for id in ["a;value:1", ";value:1", "a;value:1;value:2", "a;value:", "none"] {
        all.push(vec![(attr::IDENTIFIER, s(id))]);
    }
    for r in [range(0, 5), range(2_147_483_647, 0), range(-1, 0), range(1, i128::from(i64::MAX)), Obj::Null] {
        all.push(vec![(attr::SELECTED_TEXT_RANGE, r), (attr::SELECTED_TEXT, s("sel")), (attr::USER_INPUT_LABELS, Obj::Array(vec![s("space"), s(""), Obj::Null, s("b")]))]);
    }
    for value in [
        "共6位数，已输入0位", "0 of 6 values entered", "0 valeur saisie sur 6", "0 von 6 Werten eingegeben", "6 中 3", "2 / 8", "2 杯咖啡 3 份", "0 0", "1 2 3", "hello",
        "6:00", "2/4", "1.6", "4-6", "06:04", "99999999999 of 6", "", "4 ⅔ 1",
    ] {
        all.push(vec![(attr::VALUE, s(value)), (attr::AUTOMATION_TYPE, Obj::Int(49))]);
        all.push(vec![(attr::VALUE, s(value)), (attr::LABEL, s("Passcode Field")), (attr::TRAITS, Obj::Int(bit::TEXT_FIELD.into()))]);
    }
    for shift in 0..64 {
        all.push(vec![(attr::TRAITS, Obj::Int(1 << shift))]);
    }
    for kind in -1..85 {
        all.push(vec![(attr::AUTOMATION_TYPE, Obj::Int(kind))]);
    }
    all.into_iter().map(|entries| {
        let given = entries.iter().map(|(k, v)| json!([*k as i64, short(v)])).collect::<Vec<_>>();
        let (e, _) = tree::element(None, &Obj::Dict(entries.into_iter().map(|(k, v)| (Obj::Int(k), v)).collect()), None, 0);
        json!({"given": given, "line": line(&e)})
    }).collect()
}

/// A value for the Swift side to build.
fn short(o: &Obj) -> Json {
    match o {
        Obj::Bool(b) => json!({"bool": b}),
        Obj::Int(i) => json!({"int": i.to_string()}),
        Obj::Real(f) => json!({"real": f.to_bits().to_string()}),
        Obj::Str(s) => json!({"str": s}),
        Obj::Array(a) => json!({"array": a.iter().map(short).collect::<Vec<_>>()}),
        Obj::Object { class, fields } => json!({"class": class, "fields": fields.iter().map(|(k, v)| json!([k, short(v)])).collect::<Vec<_>>()}),
        _ => Json::Null,
    }
}

#[tokio::main(flavor = "current_thread")]
async fn main() {
    let all = json!({
        "messages": messages(), "requests": requests(), "archives": archives(), "arguments": arguments().await, "elements": elements(), "session": session().await,
    });
    println!("{}", serde_json::to_string(&all).unwrap());
}
