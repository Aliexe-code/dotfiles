package store

import "fmt"

type Usr struct {
	ID   int
	Name string
}

var data = map[int]Usr{1: {1, "ann"}, 2: {2, "bob"}}

func GetUsr(id int) (Usr, error) {
	u, ok := data[id]
	if !ok {
		return Usr{}, fmt.Errorf("usr %d not found", id)
	}
	return u, nil
}

func ListUsrs() []Usr {
	out := []Usr{}
	for i := 1; i <= len(data); i++ {
		out = append(out, data[i])
	}
	return out
}
