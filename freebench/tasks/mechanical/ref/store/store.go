package store

import "fmt"

// User is a stored user.
type User struct {
	ID   int
	Name string
}

var data = map[int]User{1: {1, "ann"}, 2: {2, "bob"}}

// GetUser returns the user with id.
func GetUser(id int) (User, error) {
	u, ok := data[id]
	if !ok {
		return User{}, fmt.Errorf("user %d not found", id)
	}
	return u, nil
}

// ListUsers returns all users in ID order.
func ListUsers() []User {
	out := []User{}
	for i := 1; i <= len(data); i++ {
		out = append(out, data[i])
	}
	return out
}
