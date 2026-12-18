use std::any::Any;
use std::collections::BTreeMap;
use std::sync::Arc;

type Opaque = Box<dyn Any + Send + Sync>;
type RouterHandler = Arc<dyn Fn(Opaque) -> Opaque + Send + Sync>;

#[derive(Clone, Default)]
pub struct RouterBuilder {
    handlers: BTreeMap<Vec<u16>, RouterHandler>,
}

pub fn empty() -> RouterBuilder {
    RouterBuilder::default()
}

pub fn _on(tag: &[u16], handler: RouterHandler, builder: &RouterBuilder) -> RouterBuilder {
    // Registration is persistent: other uses of the original builder retain
    // their handlers, and replacing a tag only changes the returned builder.
    let mut next = builder.clone();
    next.handlers.insert(tag.to_vec(), handler);
    next
}

pub fn _build(
    builder: &RouterBuilder,
    fallback: impl Fn(Opaque) -> Opaque,
    tag: &[u16],
    payload: Opaque,
    original: Opaque,
) -> Opaque {
    match builder.handlers.get(tag) {
        Some(handler) => handler(payload),
        None => fallback(original),
    }
}
