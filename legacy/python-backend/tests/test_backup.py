from pathlib import Path
import sqlite3
import importlib.util


def test_encrypted_backup_round_trip(tmp_path: Path):
    db = tmp_path / "source.sqlite3"
    restored = tmp_path / "restored.sqlite3"
    backup = tmp_path / "backup.psb"
    conn = sqlite3.connect(db)
    conn.execute("create table t (value text)")
    conn.execute("insert into t values ('private-data')")
    conn.commit(); conn.close()

    script = Path(__file__).resolve().parents[2] / "scripts" / "encrypted_backup.py"
    spec = importlib.util.spec_from_file_location("encrypted_backup", script)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    answers = iter(("correct", "correct", "correct"))
    module.getpass.getpass = lambda _: next(answers)
    module.main(["create", str(db), str(backup)])
    module.main(["restore", str(backup), str(restored)])
    assert restored.read_bytes() == db.read_bytes()
