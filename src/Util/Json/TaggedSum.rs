use serde_json::Value;

pub fn fixTaggedSumRepMissingValue(mut value: Option<Value>) -> Option<Value> {
    // Only records with a string tag and no value property are widened.
    // An existing null property remains present and unchanged.
    if let Some(Value::Object(ref mut map)) = value {
        if map.get("type").is_some_and(Value::is_string) && !map.contains_key("value") {
            map.insert("value".to_owned(), Value::Null);
        }
    }
    value
}
