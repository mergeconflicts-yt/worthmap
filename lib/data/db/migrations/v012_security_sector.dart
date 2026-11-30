// P4-13 (SPEC 6.7, 4.5; DESIGN 6.7 HoldingsCard): schema version 12 adds the
// recorded sector of a security.
//
// The sector is authored or comes from the instrument details the person
// enabled (SPEC 10.5). It is optional: a security without a sector keeps NULL
// and the holdings card shows Missing, never an invented class. A fund is not
// split into the sectors inside it (SPEC 6.7, X43d).

const String migrationV12Sql = r'''
ALTER TABLE securities ADD COLUMN sector TEXT CHECK (sector IS NULL OR length(sector) BETWEEN 1 AND 64);
''';
