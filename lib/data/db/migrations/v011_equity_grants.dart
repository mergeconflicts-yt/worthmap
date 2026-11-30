// P4-09 (SPEC 9.5; DATABASE_DESIGN 4.11; DECISIONS `CLOSED-G09-EXPECTED`):
// schema version 11 adds the shares-from-work records.
//
// A grant is authored one-to-one metadata on an equity plan account: the
// employer, the security, the plan type and the total shares. A schedule is
// the authored RRULE and the shares per event; it holds the tax method only,
// never a tax amount. A vest event is one dated occurrence: Expected until a
// confirmation records the shares received, the shares sold for tax and the
// withholding (SPEC 9.5). No row here changes a holding or a cash balance by
// itself.

const String migrationV11Sql = r'''
CREATE TABLE equity_grants (
  id TEXT PRIMARY KEY NOT NULL CHECK ( length(CAST(id AS BLOB)) = 36 AND instr(id,char(0)) = 0 AND substr(id,9,1) = '-' AND substr(id,14,1) = '-' AND substr(id,19,1) = '-' AND substr(id,24,1) = '-' AND substr(id,15,1) = '7' AND substr(id,20,1) IN ('8','9','a','b') AND length(replace(id,'-','')) = 32 AND replace(id,'-','') NOT GLOB '*[^0-9a-f]*' ),
  entity_kind TEXT GENERATED ALWAYS AS ('equity_grants') VIRTUAL,
  created_at INTEGER NOT NULL CHECK (created_at >= 0),
  updated_at INTEGER NOT NULL CHECK (updated_at >= 0),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR deleted_at >= 0),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision >= 1),
  account_id TEXT NOT NULL REFERENCES accounts(id),
  employer TEXT NOT NULL CHECK (length(employer) BETWEEN 1 AND 256),
  security_id TEXT NOT NULL REFERENCES securities(id),
  type TEXT NOT NULL CHECK (type IN ('rsu','espp','option','other')),
  grant_date TEXT NOT NULL CHECK ((length(grant_date) = 10 AND grant_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND grant_date BETWEEN '0001-01-01' AND '9999-12-31' AND date(grant_date, '+0 days') IS grant_date)),
  total_shares_decimal TEXT NOT NULL CHECK (instr(total_shares_decimal, char(0)) = 0 AND typeof(total_shares_decimal) = 'text' AND length(total_shares_decimal) BETWEEN 1 AND 78 AND total_shares_decimal NOT GLOB '*[^0-9.-]*' AND length(replace(replace(total_shares_decimal,'-',''),'.','')) BETWEEN 1 AND 76 AND instr(substr(total_shares_decimal,2),'-') = 0 AND length(total_shares_decimal) - length(replace(total_shares_decimal,'.','')) <= 1 AND substr((CASE WHEN substr(total_shares_decimal,1,1) = '-' THEN substr(total_shares_decimal,2) ELSE total_shares_decimal END),1,1) BETWEEN '0' AND '9' AND substr(total_shares_decimal,-1) BETWEEN '0' AND '9' AND (CASE WHEN substr(total_shares_decimal,1,1) = '-' THEN substr(total_shares_decimal,2) ELSE total_shares_decimal END) NOT GLOB '0[0-9]*' AND total_shares_decimal <> '-0' AND (instr(total_shares_decimal,'.') = 0 OR (substr(total_shares_decimal,-1) <> '.' AND length(total_shares_decimal) - instr(total_shares_decimal,'.') <= 38)) AND substr(total_shares_decimal,1,1) <> '-' AND total_shares_decimal <> '0'),
  FOREIGN KEY (id, entity_kind) REFERENCES entity_registry(id, entity_kind) DEFERRABLE INITIALLY DEFERRED
) STRICT;
CREATE TRIGGER equity_grants_identity AFTER INSERT ON equity_grants BEGIN INSERT INTO entity_registry(id, entity_kind) VALUES (NEW.id, 'equity_grants'); END;
CREATE TRIGGER equity_grants_revision BEFORE UPDATE ON equity_grants WHEN NEW.id IS NOT OLD.id OR NEW.created_at IS NOT OLD.created_at OR NEW.revision < OLD.revision + 1 BEGIN SELECT RAISE(ABORT, 'invalid_entity_revision'); END;
CREATE TRIGGER equity_grants_retain BEFORE DELETE ON equity_grants BEGIN SELECT RAISE(ABORT, 'authored_record_requires_soft_delete'); END;

CREATE TABLE vest_schedules (
  id TEXT PRIMARY KEY NOT NULL CHECK ( length(CAST(id AS BLOB)) = 36 AND instr(id,char(0)) = 0 AND substr(id,9,1) = '-' AND substr(id,14,1) = '-' AND substr(id,19,1) = '-' AND substr(id,24,1) = '-' AND substr(id,15,1) = '7' AND substr(id,20,1) IN ('8','9','a','b') AND length(replace(id,'-','')) = 32 AND replace(id,'-','') NOT GLOB '*[^0-9a-f]*' ),
  entity_kind TEXT GENERATED ALWAYS AS ('vest_schedules') VIRTUAL,
  created_at INTEGER NOT NULL CHECK (created_at >= 0),
  updated_at INTEGER NOT NULL CHECK (updated_at >= 0),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR deleted_at >= 0),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision >= 1),
  grant_id TEXT NOT NULL REFERENCES equity_grants(id),
  rrule TEXT NOT NULL CHECK (length(rrule) BETWEEN 1 AND 4096),
  shares_per_event_decimal TEXT NOT NULL CHECK (instr(shares_per_event_decimal, char(0)) = 0 AND typeof(shares_per_event_decimal) = 'text' AND length(shares_per_event_decimal) BETWEEN 1 AND 78 AND shares_per_event_decimal NOT GLOB '*[^0-9.-]*' AND length(replace(replace(shares_per_event_decimal,'-',''),'.','')) BETWEEN 1 AND 76 AND instr(substr(shares_per_event_decimal,2),'-') = 0 AND length(shares_per_event_decimal) - length(replace(shares_per_event_decimal,'.','')) <= 1 AND substr((CASE WHEN substr(shares_per_event_decimal,1,1) = '-' THEN substr(shares_per_event_decimal,2) ELSE shares_per_event_decimal END),1,1) BETWEEN '0' AND '9' AND substr(shares_per_event_decimal,-1) BETWEEN '0' AND '9' AND (CASE WHEN substr(shares_per_event_decimal,1,1) = '-' THEN substr(shares_per_event_decimal,2) ELSE shares_per_event_decimal END) NOT GLOB '0[0-9]*' AND shares_per_event_decimal <> '-0' AND (instr(shares_per_event_decimal,'.') = 0 OR (substr(shares_per_event_decimal,-1) <> '.' AND length(shares_per_event_decimal) - instr(shares_per_event_decimal,'.') <= 38)) AND substr(shares_per_event_decimal,1,1) <> '-' AND shares_per_event_decimal <> '0'),
  first_date TEXT NOT NULL CHECK ((length(first_date) = 10 AND first_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND first_date BETWEEN '0001-01-01' AND '9999-12-31' AND date(first_date, '+0 days') IS first_date)),
  last_date TEXT CHECK (last_date IS NULL OR (length(last_date) = 10 AND last_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND last_date BETWEEN '0001-01-01' AND '9999-12-31' AND date(last_date, '+0 days') IS last_date)),
  tax_withholding_method TEXT NOT NULL CHECK (tax_withholding_method IN ('sellToCover','netShares','none','unknown')),
  CHECK (last_date IS NULL OR last_date >= first_date),
  FOREIGN KEY (id, entity_kind) REFERENCES entity_registry(id, entity_kind) DEFERRABLE INITIALLY DEFERRED
) STRICT;
CREATE TRIGGER vest_schedules_identity AFTER INSERT ON vest_schedules BEGIN INSERT INTO entity_registry(id, entity_kind) VALUES (NEW.id, 'vest_schedules'); END;
CREATE TRIGGER vest_schedules_revision BEFORE UPDATE ON vest_schedules WHEN NEW.id IS NOT OLD.id OR NEW.created_at IS NOT OLD.created_at OR NEW.revision < OLD.revision + 1 BEGIN SELECT RAISE(ABORT, 'invalid_entity_revision'); END;
CREATE TRIGGER vest_schedules_retain BEFORE DELETE ON vest_schedules BEGIN SELECT RAISE(ABORT, 'authored_record_requires_soft_delete'); END;
CREATE INDEX vest_schedules_grant ON vest_schedules(grant_id) WHERE deleted_at IS NULL;

CREATE TABLE vest_events (
  id TEXT PRIMARY KEY NOT NULL CHECK ( length(CAST(id AS BLOB)) = 36 AND instr(id,char(0)) = 0 AND substr(id,9,1) = '-' AND substr(id,14,1) = '-' AND substr(id,19,1) = '-' AND substr(id,24,1) = '-' AND substr(id,15,1) = '7' AND substr(id,20,1) IN ('8','9','a','b') AND length(replace(id,'-','')) = 32 AND replace(id,'-','') NOT GLOB '*[^0-9a-f]*' ),
  entity_kind TEXT GENERATED ALWAYS AS ('vest_events') VIRTUAL,
  created_at INTEGER NOT NULL CHECK (created_at >= 0),
  updated_at INTEGER NOT NULL CHECK (updated_at >= 0),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR deleted_at >= 0),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision >= 1),
  grant_id TEXT NOT NULL REFERENCES equity_grants(id),
  date TEXT NOT NULL CHECK ((length(date) = 10 AND date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date BETWEEN '0001-01-01' AND '9999-12-31' AND date(date, '+0 days') IS date)),
  shares_expected_decimal TEXT NOT NULL CHECK (instr(shares_expected_decimal, char(0)) = 0 AND typeof(shares_expected_decimal) = 'text' AND length(shares_expected_decimal) BETWEEN 1 AND 78 AND shares_expected_decimal NOT GLOB '*[^0-9.-]*' AND length(replace(replace(shares_expected_decimal,'-',''),'.','')) BETWEEN 1 AND 76 AND instr(substr(shares_expected_decimal,2),'-') = 0 AND length(shares_expected_decimal) - length(replace(shares_expected_decimal,'.','')) <= 1 AND substr((CASE WHEN substr(shares_expected_decimal,1,1) = '-' THEN substr(shares_expected_decimal,2) ELSE shares_expected_decimal END),1,1) BETWEEN '0' AND '9' AND substr(shares_expected_decimal,-1) BETWEEN '0' AND '9' AND (CASE WHEN substr(shares_expected_decimal,1,1) = '-' THEN substr(shares_expected_decimal,2) ELSE shares_expected_decimal END) NOT GLOB '0[0-9]*' AND shares_expected_decimal <> '-0' AND (instr(shares_expected_decimal,'.') = 0 OR (substr(shares_expected_decimal,-1) <> '.' AND length(shares_expected_decimal) - instr(shares_expected_decimal,'.') <= 38)) AND substr(shares_expected_decimal,1,1) <> '-' AND shares_expected_decimal <> '0'),
  shares_received_decimal TEXT CHECK (shares_received_decimal IS NULL OR (instr(shares_received_decimal, char(0)) = 0 AND typeof(shares_received_decimal) = 'text' AND length(shares_received_decimal) BETWEEN 1 AND 78 AND shares_received_decimal NOT GLOB '*[^0-9.-]*' AND length(replace(replace(shares_received_decimal,'-',''),'.','')) BETWEEN 1 AND 76 AND instr(substr(shares_received_decimal,2),'-') = 0 AND length(shares_received_decimal) - length(replace(shares_received_decimal,'.','')) <= 1 AND substr((CASE WHEN substr(shares_received_decimal,1,1) = '-' THEN substr(shares_received_decimal,2) ELSE shares_received_decimal END),1,1) BETWEEN '0' AND '9' AND substr(shares_received_decimal,-1) BETWEEN '0' AND '9' AND (CASE WHEN substr(shares_received_decimal,1,1) = '-' THEN substr(shares_received_decimal,2) ELSE shares_received_decimal END) NOT GLOB '0[0-9]*' AND shares_received_decimal <> '-0' AND (instr(shares_received_decimal,'.') = 0 OR (substr(shares_received_decimal,-1) <> '.' AND length(shares_received_decimal) - instr(shares_received_decimal,'.') <= 38)) AND substr(shares_received_decimal,1,1) <> '-')),
  shares_sold_for_tax_decimal TEXT CHECK (shares_sold_for_tax_decimal IS NULL OR (instr(shares_sold_for_tax_decimal, char(0)) = 0 AND typeof(shares_sold_for_tax_decimal) = 'text' AND length(shares_sold_for_tax_decimal) BETWEEN 1 AND 78 AND shares_sold_for_tax_decimal NOT GLOB '*[^0-9.-]*' AND length(replace(replace(shares_sold_for_tax_decimal,'-',''),'.','')) BETWEEN 1 AND 76 AND instr(substr(shares_sold_for_tax_decimal,2),'-') = 0 AND length(shares_sold_for_tax_decimal) - length(replace(shares_sold_for_tax_decimal,'.','')) <= 1 AND substr((CASE WHEN substr(shares_sold_for_tax_decimal,1,1) = '-' THEN substr(shares_sold_for_tax_decimal,2) ELSE shares_sold_for_tax_decimal END),1,1) BETWEEN '0' AND '9' AND substr(shares_sold_for_tax_decimal,-1) BETWEEN '0' AND '9' AND (CASE WHEN substr(shares_sold_for_tax_decimal,1,1) = '-' THEN substr(shares_sold_for_tax_decimal,2) ELSE shares_sold_for_tax_decimal END) NOT GLOB '0[0-9]*' AND shares_sold_for_tax_decimal <> '-0' AND (instr(shares_sold_for_tax_decimal,'.') = 0 OR (substr(shares_sold_for_tax_decimal,-1) <> '.' AND length(shares_sold_for_tax_decimal) - instr(shares_sold_for_tax_decimal,'.') <= 38)) AND substr(shares_sold_for_tax_decimal,1,1) <> '-')),
  tax_withheld_minor INTEGER CHECK (tax_withheld_minor IS NULL OR tax_withheld_minor >= 0),
  currency TEXT NOT NULL REFERENCES currencies(code),
  status TEXT NOT NULL CHECK (status IN ('upcoming','toConfirm','confirmed','skipped')),
  CHECK ((status = 'confirmed' AND shares_received_decimal IS NOT NULL) OR (status <> 'confirmed' AND shares_received_decimal IS NULL)),
  CHECK ((shares_sold_for_tax_decimal IS NULL) = (tax_withheld_minor IS NULL)),
  FOREIGN KEY (id, entity_kind) REFERENCES entity_registry(id, entity_kind) DEFERRABLE INITIALLY DEFERRED
) STRICT;
CREATE TRIGGER vest_events_identity AFTER INSERT ON vest_events BEGIN INSERT INTO entity_registry(id, entity_kind) VALUES (NEW.id, 'vest_events'); END;
CREATE TRIGGER vest_events_revision BEFORE UPDATE ON vest_events WHEN NEW.id IS NOT OLD.id OR NEW.created_at IS NOT OLD.created_at OR NEW.revision < OLD.revision + 1 BEGIN SELECT RAISE(ABORT, 'invalid_entity_revision'); END;
CREATE TRIGGER vest_events_retain BEFORE DELETE ON vest_events BEGIN SELECT RAISE(ABORT, 'authored_record_requires_soft_delete'); END;
CREATE UNIQUE INDEX vest_events_grant_date ON vest_events(grant_id, date) WHERE deleted_at IS NULL;
CREATE INDEX vest_events_date ON vest_events(date, status) WHERE deleted_at IS NULL;
''';
