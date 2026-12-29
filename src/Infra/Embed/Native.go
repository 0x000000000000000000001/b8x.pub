package Infra_Embed_Native

// Fallback for --single-target go / standalone gopurs without @Python worker.
func EmbedOneImpl(text string) []float64 {
	return []float64{}
}

func EmbedBatchImpl(texts []string) [][]float64 {
	out := make([][]float64, len(texts))
	for i := range out {
		out[i] = []float64{}
	}
	return out
}
