// Package checkgolinkable exists so check-go-linkable.sh can run Go's cgo checks on lib/.
package checkgolinkable

/*
#cgo LDFLAGS: -L${SRCDIR}/lib -lmongosqlwrapper
*/
import "C"
