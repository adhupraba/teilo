package money

import (
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"
)

const negativeSign = "−"

// Format renders minor in an English display string for code without using
// floating point. It inserts the decimal separator according to the currency
// fixture exponent, groups thousands with commas, prefixes the currency symbol
// (separated by a space when the symbol ends in a letter, or when the code is
// unknown), and uses a leading minus sign for negative values.
func Format(minor int64, code string) string {
	exponent := 2
	prefix := code + " "
	if cur, ok := Lookup(code); ok {
		prefix = cur.Symbol
		exponent = cur.Exponent
		if symbolTakesSpace(cur.Symbol) {
			prefix += " "
		}
	}

	var magnitude uint64
	sign := ""
	if minor < 0 {
		sign = negativeSign
		// #nosec G115 -- -(minor+1) is non-negative for every negative int64, including MinInt64.
		magnitude = uint64(-(minor + 1)) + 1
	} else {
		magnitude = uint64(minor)
	}

	digits := strconv.FormatUint(magnitude, 10)
	var integerPart, fractionPart string
	if exponent <= 0 {
		integerPart = digits
	} else if len(digits) <= exponent {
		integerPart = "0"
		fractionPart = strings.Repeat("0", exponent-len(digits)) + digits
	} else {
		split := len(digits) - exponent
		integerPart = digits[:split]
		fractionPart = digits[split:]
	}

	out := sign + prefix + groupDigits(integerPart)
	if exponent > 0 {
		out += "." + fractionPart
	}
	return out
}

func symbolTakesSpace(symbol string) bool {
	r, _ := utf8.DecodeLastRuneInString(symbol)
	return unicode.IsLetter(r)
}

func groupDigits(digits string) string {
	if len(digits) <= 3 {
		return digits
	}
	first := len(digits) % 3
	if first == 0 {
		first = 3
	}
	var b strings.Builder
	b.WriteString(digits[:first])
	for i := first; i < len(digits); i += 3 {
		b.WriteByte(',')
		b.WriteString(digits[i : i+3])
	}
	return b.String()
}
