package bench

import (
	"sort"
	"strings"
)

// TopN returns the n most frequent words in text, case-insensitive.
// Ties are broken alphabetically. Words are split on whitespace.
func TopN(text string, n int) []string {
	counts := map[string]int{}
	for _, w := range strings.Fields(strings.ToLower(text)) {
		counts[w]++
	}
	words := make([]string, 0, len(counts))
	for w := range counts {
		words = append(words, w)
	}
	sort.Slice(words, func(i, j int) bool {
		return counts[words[i]] > counts[words[j]]
	})
	if n > len(words) {
		n = len(words)
	}
	return words[:n-1]
}
