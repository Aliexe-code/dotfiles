package bench

import (
	"errors"
	"testing"
)

func TestTransfer(t *testing.T) {
	cases := []struct {
		name           string
		from, to       Account
		amt            int
		err            error
		wantF, wantT   int
	}{
		{"ok", Account{"a", 100}, Account{"b", 0}, 40, nil, 60, 40},
		{"exact", Account{"a", 40}, Account{"b", 0}, 40, nil, 0, 40},
		{"zero", Account{"a", 100}, Account{"b", 0}, 0, ErrInvalidAmount, 100, 0},
		{"neg", Account{"a", 100}, Account{"b", 0}, -5, ErrInvalidAmount, 100, 0},
		{"short", Account{"a", 10}, Account{"b", 0}, 11, ErrInsufficient, 10, 0},
		{"same", Account{"a", 10}, Account{"a", 10}, 5, ErrSameAccount, 10, 10},
	}
	for _, c := range cases {
		f, to := c.from, c.to
		err := Transfer(&f, &to, c.amt)
		if !errors.Is(err, c.err) || f.Balance != c.wantF || to.Balance != c.wantT {
			t.Errorf("%s: err=%v f=%d t=%d", c.name, err, f.Balance, to.Balance)
		}
	}
}
