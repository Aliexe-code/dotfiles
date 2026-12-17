package main

import (
	"fmt"

	"bench/api"
	"bench/store"
)

func main() {
	u, _ := store.GetUser(1)
	fmt.Println(u.Name, api.Name(2), api.Count())
}
