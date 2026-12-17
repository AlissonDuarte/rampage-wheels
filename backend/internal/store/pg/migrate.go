package pg

import (
	"context"
	"database/sql"
	"errors"
	"fmt"

	"github.com/golang-migrate/migrate/v4"
	pgxmigrate "github.com/golang-migrate/migrate/v4/database/pgx/v5"
	"github.com/golang-migrate/migrate/v4/source/iofs"
	_ "github.com/jackc/pgx/v5/stdlib" // registra o driver "pgx" do database/sql

	"github.com/clashofcars/backend/migrations"
)

// Migrate aplica as migrações embutidas usando golang-migrate. Usa uma
// conexão *sql.DB separada (via stdlib) para não interferir no pool principal.
func (s *Store) Migrate(ctx context.Context) error {
	src, err := iofs.New(migrations.FS, ".")
	if err != nil {
		return fmt.Errorf("iofs migrations: %w", err)
	}

	db, err := sql.Open("pgx", s.dsn)
	if err != nil {
		return fmt.Errorf("abrir sql.DB para migrações: %w", err)
	}
	defer db.Close()

	driver, err := pgxmigrate.WithInstance(db, &pgxmigrate.Config{})
	if err != nil {
		return fmt.Errorf("driver migrate: %w", err)
	}
	m, err := migrate.NewWithInstance("iofs", src, "pgx5", driver)
	if err != nil {
		return fmt.Errorf("migrate init: %w", err)
	}
	if err := m.Up(); err != nil && !errors.Is(err, migrate.ErrNoChange) {
		_, _ = m.Close()
		return fmt.Errorf("migrate up: %w", err)
	}
	srcErr, dbErr := m.Close()
	if srcErr != nil || dbErr != nil {
		return fmt.Errorf("migrate close: %v %v", srcErr, dbErr)
	}
	return nil
}
