//! A PNG as the core shrinks it, to compare with: cargo run --example vectors_picture -- <png> <jpeg>
fn main() {
    let args: Vec<String> = std::env::args().collect();
    let (jpeg, width, height) = phonecore::image::shrink(&std::fs::read(&args[1]).unwrap()).unwrap();
    println!("{} KB {width}x{height}", jpeg.len() / 1024);
    std::fs::write(&args[2], jpeg).unwrap();
}
