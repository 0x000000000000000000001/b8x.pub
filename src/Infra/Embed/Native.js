// Fallback for --single-target js / standalone purjs without @Python worker.
export const embedOneImpl = (_text) => () => [];
export const embedBatchImpl = (texts) => () => texts.map(() => []);
