package server

import (
	"encoding/json"
	"net/http"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/claims"
)

// handleClaims answers POST /api/claims: the request's source with its edits
// made to the interface model, as { source }, or why they cannot be.
func (s *Server) handleClaims(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Source string        `json:"source"`
		Edits  []claims.Edit `json:"edits"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeJSONError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	source, err := claims.Apply(req.Source, req.Edits)
	if err != nil {
		writeJSONError(w, http.StatusUnprocessableEntity, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"source": source})
}
