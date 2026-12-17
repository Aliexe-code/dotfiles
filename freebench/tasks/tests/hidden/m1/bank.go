package bench

import "errors"

var (
	ErrInvalidAmount = errors.New("amount must be positive")
	ErrInsufficient  = errors.New("insufficient funds")
	ErrSameAccount   = errors.New("cannot transfer to the same account")
)

type Account struct {
	ID      string
	Balance int
}

// Transfer moves amt from one account to another.
// amt must be > 0; from must hold at least amt; from and to must differ (by ID).
// On error, neither balance changes.
func Transfer(from, to *Account, amt int) error {
	if amt <= 0 {
		return ErrInvalidAmount
	}
	if from.ID == to.ID {
		return ErrSameAccount
	}
	if from.Balance <= amt {
		return ErrInsufficient
	}
	from.Balance -= amt
	to.Balance += amt
	return nil
}
