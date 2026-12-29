// Fallback for --single-target rust / standalone purust without @Python worker.
pub fn embedOneImpl(_text: &str) -> Vec<f64> {
    Vec::new()
}

pub fn embedBatchImpl(texts: Vec<String>) -> Vec<Vec<f64>> {
    vec![Vec::new(); texts.len()]
}
