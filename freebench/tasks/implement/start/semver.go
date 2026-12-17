package bench

// Compare compares two semantic versions and returns -1 if a < b, 0 if equal, 1 if a > b.
//
// Spec:
//   - Format: [v]MAJOR.MINOR.PATCH[-PRERELEASE]; a leading "v" is optional.
//   - MAJOR, MINOR, PATCH are non-negative integers without leading zeros ("01" is invalid, "0" is valid).
//   - PRERELEASE is one or more dot-separated identifiers of [0-9A-Za-z-], none empty.
//   - Build metadata ("+...") is NOT supported: return an error.
//   - Ordering follows semver 2.0: compare MAJOR, MINOR, PATCH numerically; a version WITH a
//     pre-release is lower than the same version without one; pre-release identifiers are compared
//     left to right: numeric identifiers numerically, alphanumeric lexically (ASCII), numeric < alphanumeric,
//     and a shorter set is lower when all preceding identifiers are equal.
//   - Any invalid input returns (0, error).
func Compare(a, b string) (int, error) {
	panic("not implemented")
}
