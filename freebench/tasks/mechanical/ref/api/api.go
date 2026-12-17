package api

import "bench/store"

func Name(id int) string {
	u, err := store.GetUser(id)
	if err != nil {
		return ""
	}
	return u.Name
}

func Count() int { return len(store.ListUsers()) }
