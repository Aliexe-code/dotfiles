package bench

import (
	"errors"
	"strconv"
	"strings"
)

type ver struct {
	n   [3]int
	pre []string
}

func parse(s string) (ver, error) {
	var v ver
	s = strings.TrimPrefix(s, "v")
	if strings.Contains(s, "+") {
		return v, errors.New("build metadata not supported")
	}
	core, pre, hasPre := strings.Cut(s, "-")
	parts := strings.Split(core, ".")
	if len(parts) != 3 {
		return v, errors.New("bad core")
	}
	for i, p := range parts {
		if p == "" || (len(p) > 1 && p[0] == '0') {
			return v, errors.New("bad number")
		}
		x, err := strconv.Atoi(p)
		if err != nil || x < 0 || strings.ContainsAny(p, "+-") {
			return v, errors.New("bad number")
		}
		v.n[i] = x
	}
	if hasPre {
		ids := strings.Split(pre, ".")
		for _, id := range ids {
			if id == "" {
				return v, errors.New("empty identifier")
			}
			for _, r := range id {
				if !(r >= '0' && r <= '9' || r >= 'a' && r <= 'z' || r >= 'A' && r <= 'Z' || r == '-') {
					return v, errors.New("bad identifier")
				}
			}
		}
		v.pre = ids
	}
	return v, nil
}

func isNum(s string) bool {
	for _, r := range s {
		if r < '0' || r > '9' {
			return false
		}
	}
	return true
}

func Compare(a, b string) (int, error) {
	x, err := parse(a)
	if err != nil {
		return 0, err
	}
	y, err := parse(b)
	if err != nil {
		return 0, err
	}
	for i := 0; i < 3; i++ {
		if x.n[i] != y.n[i] {
			if x.n[i] < y.n[i] {
				return -1, nil
			}
			return 1, nil
		}
	}
	switch {
	case len(x.pre) == 0 && len(y.pre) == 0:
		return 0, nil
	case len(x.pre) == 0:
		return 1, nil
	case len(y.pre) == 0:
		return -1, nil
	}
	for i := 0; i < len(x.pre) && i < len(y.pre); i++ {
		p, q := x.pre[i], y.pre[i]
		if p == q {
			continue
		}
		pn, qn := isNum(p), isNum(q)
		switch {
		case pn && qn:
			pi, _ := strconv.Atoi(p)
			qi, _ := strconv.Atoi(q)
			if pi < qi {
				return -1, nil
			}
			return 1, nil
		case pn:
			return -1, nil
		case qn:
			return 1, nil
		case p < q:
			return -1, nil
		default:
			return 1, nil
		}
	}
	switch {
	case len(x.pre) < len(y.pre):
		return -1, nil
	case len(x.pre) > len(y.pre):
		return 1, nil
	}
	return 0, nil
}
