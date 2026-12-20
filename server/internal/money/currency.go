// Package money provides the pinned currency fixture, integer minor-unit split
// allocation and validation, pairwise ledger balances, and English formatting
// used by Teilo's money path.
package money

import (
	_ "embed"
	"encoding/json"
	"fmt"
)

// Currency is the pinned metadata for one ISO 4217 currency.
type Currency struct {
	Code     string `json:"code"`
	Name     string `json:"name"`
	Symbol   string `json:"symbol"`
	Exponent int    `json:"exponent"`
}

type currencyFixture struct {
	CLDRVersion string     `json:"cldr_version"`
	Currencies  []Currency `json:"currencies"`
}

//go:embed fixtures/currencies.json
var currenciesJSON []byte

var currencyTable = mustParse(currenciesJSON)

func parseCurrencies(data []byte) (map[string]Currency, error) {
	var fixture currencyFixture
	if err := json.Unmarshal(data, &fixture); err != nil {
		return nil, fmt.Errorf("parse currency fixture: %w", err)
	}
	table := make(map[string]Currency, len(fixture.Currencies))
	for _, c := range fixture.Currencies {
		table[c.Code] = c
	}
	return table, nil
}

func mustParse(data []byte) map[string]Currency {
	table, err := parseCurrencies(data)
	if err != nil {
		panic(err)
	}
	return table
}

// Currencies returns a defensive copy of all pinned currencies keyed by code.
func Currencies() map[string]Currency {
	out := make(map[string]Currency, len(currencyTable))
	for code, c := range currencyTable {
		out[code] = c
	}
	return out
}

// Lookup returns the pinned metadata for code and whether it is known.
func Lookup(code string) (Currency, bool) {
	c, ok := currencyTable[code]
	return c, ok
}
