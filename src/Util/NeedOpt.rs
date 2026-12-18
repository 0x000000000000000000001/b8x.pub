use serde_json::Value;

pub const jsonNull: Value = Value::Null;

pub fn isNull(value: &Option<Value>) -> bool {
    matches!(value, Some(Value::Null))
}
