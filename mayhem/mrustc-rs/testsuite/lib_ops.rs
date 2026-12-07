#![feature(no_core,lang_items)]
#![no_core]
#[lang="sized"] trait Sized {}
#[lang="copy"] trait Copy {}
pub fn f(x:i32)->i32{x}
pub mod a { pub mod b { pub struct S; pub fn g() -> S { S } } }
use a::b::{S, g};
pub fn h() -> S { g() }
macro_rules! m { ($e:expr) => { f($e) } }
pub fn k() -> i32 { m!(3) }
pub mod ops { pub struct RangeFull; pub struct Range<T>{pub start:T,pub end:T} pub struct RangeFrom<T>{pub start:T} pub struct RangeTo<T>{pub end:T} pub struct RangeInclusive<T>{pub start:T,pub end:T} pub struct RangeToInclusive<T>{pub end:T} }
