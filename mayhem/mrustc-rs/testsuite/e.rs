#![feature(no_core,lang_items)]
#![no_core]
#[lang="sized"] trait Sized {}
pub fn f(x:i32)->i32{x}
pub mod ops { pub struct RangeFull; pub struct Range<T>{pub start:T,pub end:T} pub struct RangeFrom<T>{pub start:T} pub struct RangeTo<T>{pub end:T} pub struct RangeInclusive<T>{pub start:T,pub end:T} pub struct RangeToInclusive<T>{pub end:T} }
