// Package migrations embute os arquivos SQL de migração para aplicação no
// start via golang-migrate (source iofs).
package migrations

import "embed"

//go:embed *.sql
var FS embed.FS
