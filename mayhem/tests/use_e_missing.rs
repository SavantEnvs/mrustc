#![feature(no_core,lang_items)]
#![no_core]
extern crate e;
pub fn k()->i32{ e::nonexistent_fn(3) }
pub mod ops { pub struct RangeFull; pub struct Range<T>{pub start:T,pub end:T} pub struct RangeFrom<T>{pub start:T} pub struct RangeTo<T>{pub end:T} pub struct RangeInclusive<T>{pub start:T,pub end:T} pub struct RangeToInclusive<T>{pub end:T} }
