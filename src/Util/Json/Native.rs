use serde_json::Value;

pub fn parseJSONImpl<R>(
    left: impl Fn(&str) -> R,
    right: impl Fn(Value) -> R,
    input: &str,
) -> R {
    match serde_json::from_str::<Value>(input) {
        Ok(value) => right(value),
        Err(error) => left(&format!("SyntaxError: {error}")),
    }
}
