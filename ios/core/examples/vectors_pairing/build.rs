//! `idevice` keeps the parts that the vectors are for to itself. So their files are taken from the crate's source as they
//! are, only without what `include!` does not take: the comments on the whole file.
use std::{env, fs, path::Path, process::Command};

fn main() {
    let asked = Command::new(env::var("CARGO").unwrap()).args(["metadata", "--format-version", "1", "--offline"]).output().unwrap();
    let text = String::from_utf8(asked.stdout).unwrap();
    let end = text.find("/idevice-0.1.69/Cargo.toml").expect("the source of idevice");
    let start = text[..end].rfind('"').unwrap() + 1;
    let source = format!("{}/idevice-0.1.69/src/remote_pairing", &text[start..end]);
    for name in ["opack.rs", "tlv.rs", "tls_psk.rs"] {
        let code = fs::read_to_string(format!("{source}/{name}")).unwrap();
        let code: String = code.lines().filter(|line| !line.starts_with("//!")).map(|line| format!("{line}\n")).collect();
        fs::write(Path::new(&env::var("OUT_DIR").unwrap()).join(name), code).unwrap();
    }
    println!("cargo:rerun-if-changed=build.rs");
}
