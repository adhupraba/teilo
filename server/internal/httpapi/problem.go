package httpapi

import (
	"encoding/json"
	"errors"
	"net/http"

	"github.com/adhupraba/teilo/server/internal/apperr"
)

// ProblemFromError maps a typed application error to the wire Problem shape.
// Unknown errors collapse to a generic internal_error with no error text so
// implementation details and PII can never leak.
func ProblemFromError(err error) Problem {
	if err == nil {
		return problemFor("internal_error", http.StatusInternalServerError, "")
	}
	var ae *apperr.Error
	if errors.As(err, &ae) && ae != nil {
		return problemFromAppError(ae)
	}
	return problemFor("internal_error", http.StatusInternalServerError, "")
}

func problemFromAppError(ae *apperr.Error) Problem {
	code := ae.Code
	if code == "" {
		code = "internal_error"
	}
	status := ae.Status
	if status < 100 || status > 599 {
		status = http.StatusInternalServerError
	}
	detail := ae.Detail
	p := problemFor(code, status, detail)
	if len(ae.FieldErrors) > 0 {
		fields := make([]ErrorField, 0, len(ae.FieldErrors))
		for _, f := range ae.FieldErrors {
			fields = append(fields, ErrorField{Field: f.Field, Message: f.Message})
		}
		p.Errors = &fields
	}
	if ae.ActorID != nil {
		id := *ae.ActorID
		p.ActorId = &id
	}
	if ae.CurrentVersion != nil {
		v := *ae.CurrentVersion
		p.CurrentVersion = &v
	}
	if ae.CurrentDeleted != nil {
		b := *ae.CurrentDeleted
		p.CurrentDeleted = &b
	}
	return p
}

func problemFor(code string, status int, detail string) Problem {
	title := http.StatusText(status)
	if title == "" {
		title = "Error"
	}
	p := Problem{
		Type:   "https://teilo.app/problems/" + code,
		Title:  title,
		Status: status,
		Code:   ProblemCode(code),
	}
	if detail != "" {
		d := detail
		p.Detail = &d
	}
	return p
}

// WriteProblem writes p as application/problem+json with its declared status.
func WriteProblem(w http.ResponseWriter, r *http.Request, p Problem) {
	_ = r
	if p.Status < 100 || p.Status > 599 {
		p.Status = http.StatusInternalServerError
	}
	if p.Code == "" {
		p.Code = ProblemCode("internal_error")
	}
	if p.Type == "" {
		p.Type = "https://teilo.app/problems/" + string(p.Code)
	}
	if p.Title == "" {
		p.Title = http.StatusText(p.Status)
		if p.Title == "" {
			p.Title = "Error"
		}
	}
	body, err := json.Marshal(p)
	if err != nil {
		http.Error(w, "internal error", http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "application/problem+json")
	w.WriteHeader(p.Status)
	_, _ = w.Write(body)
}

// WriteError maps err through ProblemFromError and writes the problem response.
func WriteError(w http.ResponseWriter, r *http.Request, err error) {
	WriteProblem(w, r, ProblemFromError(err))
}
