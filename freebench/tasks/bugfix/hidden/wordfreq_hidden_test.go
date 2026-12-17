package bench

import (
	"reflect"
	"testing"
)

func TestTopNHidden(t *testing.T) {
	if got := TopN("e e d d c c b a", 4); !reflect.DeepEqual(got, []string{"c", "d", "e", "a"}) {
		t.Errorf("ties: got %v", got)
	}
	if got := TopN("a", -1); len(got) != 0 {
		t.Errorf("negative n: got %v", got)
	}
}
