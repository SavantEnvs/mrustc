#![feature(no_core,lang_items)]
#![no_core]
#[lang="sized"] trait Sized {}
pub struct A; pub struct B;
pub fn f()->A{ B }
