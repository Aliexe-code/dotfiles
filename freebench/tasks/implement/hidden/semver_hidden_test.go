package bench

import "testing"

func TestCompareHidden(t *testing.T) {
	ok := []struct {
		a, b string
		want int
	}{
		{"1.0.0", "1.0.0", 0}, {"v1.2.3", "1.2.3", 0}, {"1.0.0", "2.0.0", -1}, {"1.10.0", "1.9.0", 1},
		{"1.0.0-alpha", "1.0.0", -1}, {"1.0.0-alpha", "1.0.0-alpha.1", -1}, {"1.0.0-alpha.1", "1.0.0-alpha.beta", -1},
		{"1.0.0-alpha.beta", "1.0.0-beta", -1}, {"1.0.0-beta.2", "1.0.0-beta.11", -1}, {"1.0.0-beta.11", "1.0.0-rc.1", -1},
		{"0.0.0", "0.0.1", -1}, {"1.0.0-rc.1", "1.0.0-rc.1", 0}, {"2.0.0", "1.99.99", 1}, {"1.0.0-a-b", "1.0.0-a", 1},
	}
	for _, c := range ok {
		got, err := Compare(c.a, c.b)
		if err != nil || got != c.want {
			t.Errorf("Compare(%q,%q) = %d,%v want %d", c.a, c.b, got, err, c.want)
		}
	}
	bad := []string{"1.0", "01.0.0", "1.0.0+build", "1.0.0-", "1.0.0-a..b", "a.b.c", "1.0.0-al$pha", "-1.0.0", "1.0.0.0", ""}
	for _, s := range bad {
		if _, err := Compare(s, "1.0.0"); err == nil {
			t.Errorf("Compare(%q) want error", s)
		}
	}
}
