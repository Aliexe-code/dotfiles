package bench

import (
	"reflect"
	"testing"
)

func TestTopN(t *testing.T) {
	cases := []struct {
		text string
		n    int
		want []string
	}{
		{"b a c a b a", 2, []string{"a", "b"}},
		{"Go go GO rust Rust zig", 3, []string{"go", "rust", "zig"}},
		{"d c b a", 2, []string{"a", "b"}},
		{"x", 5, []string{"x"}},
		{"", 3, []string{}},
		{"a b", 0, []string{}},
	}
	for _, c := range cases {
		if got := TopN(c.text, c.n); !reflect.DeepEqual(got, c.want) {
			t.Errorf("TopN(%q,%d) = %v, want %v", c.text, c.n, got, c.want)
		}
	}
}
