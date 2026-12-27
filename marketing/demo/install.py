"""Install a generated campaign in a dedicated, empty HollyBike club.

psql uses its usual local connection settings. Only the explicit commit mode
writes to the database. The portable campaign never contains login secrets.
"""

import argparse
import hashlib
import json
import re
import secrets
import subprocess
from base64 import b64decode, b64encode
from collections import Counter
from pathlib import Path
from uuid import NAMESPACE_URL, uuid5

# Check every sequence we reference before the first insert. Never reset a sequence.
PK = dict(
    users="id_user",
    events="id_event",
    journeys="id_journey",
    positions="id_position",
    event_journey_steps="id_event_journey_step",
    event_participations="id_participation",
    event_images="id_event_image",
    users_journeys="id_user_journey",
    ride_polls="id",
    club_places="id",
    rider_bikes="id",
    notifications="id_notification",
)
TABLES = list(PK) + [
    "event_participation_step_journeys",
    "event_ride_members",
    "event_waitlist",
    "event_trips",
    "fuel_range_shares",
    "rider_maintenance",
    "club_place_posts",
    "ride_poll_answers",
    "expenses",
    "invitations",
    "moderation_reports",
]
EMPTY = [t for t in TABLES if t != "users"] + ["users_events_positions", "notification_outbox"]


def require(test, message):
    if not test:
        raise ValueError(message)


def sequence(t):
    return (
        "(SELECT coalesce(last_value + increment_by, start_value) FROM pg_sequences "
        "WHERE schemaname='public' AND cache_size=1 AND increment_by=1 AND "
        f"('public.'||sequencename)=pg_get_serial_sequence('public.{t}','{PK[t]}'))"
    )


def snapshot():
    seqs = ",".join(f"'{t}',{sequence(t)}" for t in PK)
    return f"""SELECT json_build_object('owner',u.id_user,'club',a.id_association,
        'revision',coalesce((a.branding::jsonb->>'revision')::int,0),'next',json_build_object({seqs}))
        FROM users u JOIN associations a ON a.id_association=u.association
        WHERE u.scope=3 AND u.status=1 AND a.name='HollyBike' AND a.picture IS NULL
          AND a.branding::jsonb - 'revision'='{{}}'::jsonb
          AND (SELECT count(*) FROM users)=1 AND (SELECT count(*) FROM associations)=1
          AND {" AND ".join("NOT EXISTS(SELECT 1 FROM " + t + ")" for t in EMPTY)};"""


def checked_snapshot(query):
    response = query(snapshot())
    require(response, "Le club doit être vide, avec son seul administrateur et sans identité existante.")
    result = json.loads(response)
    require(
        set(result["next"]) == set(PK)
        and all(
            type(n) is int and n > 0 for n in [result["owner"], result["club"], *result["next"].values()]
        ),
        "Schéma incompatible",
    )
    return result


def quote(value):
    if value is None:
        return "NULL"
    if isinstance(value, bytes):
        return "decode('" + b64encode(value).decode() + "','base64')"
    if isinstance(value, (float, int, bool)):
        return json.dumps(value, allow_nan=False)
    if not isinstance(value, str):
        value = json.dumps(value, separators=(",", ":"), ensure_ascii=False, allow_nan=False)
    return "'" + value.replace("'", "''") + "'"


def resolve(value, refs):
    if isinstance(value, list):
        return [resolve(item, refs) for item in value]
    if not isinstance(value, dict):
        return value
    if "$ref" in value:
        return refs[value["$ref"]]
    if "$binary" in value:
        return b64decode(value["$binary"], validate=True)
    if "$concat" in value:
        return "".join(str(resolve(part, refs)) for part in value["$concat"])
    return {k: resolve(v, refs) for k, v in value.items()}


def load(folder):
    raw = (folder / "campaign.json").read_bytes()
    model = json.loads(raw)
    require(
        model["version"] == 1 and re.fullmatch(r"galibier-\d{8}-\d{6}", model["prefix"]), "Format inconnu"
    )
    return model, hashlib.sha256(raw).hexdigest()


def prepare(folder, state):
    model, digest = load(folder)
    counters = state["next"].copy()
    refs = dict(u0=state["owner"], club=state["club"])
    for table, values, tag in model["rows"]:
        require(
            table in TABLES and all(re.fullmatch("[a-z_]+", k) for k in values), "Table ou colonne inconnue"
        )
        if tag is not None:
            require(table in PK and tag not in refs, "Référence en double " + str(tag))
            refs[tag] = counters[table]
        if table in PK:
            counters[table] += 1
    # Older archives contain sketches. Leave them eligible for the API's automatic map refresh.
    preview_format = model.get("previewFormat", "route-v3")
    require(preview_format in ("route-v3", "map-v3"), "Format d’aperçu inconnu")
    remap = {}
    for tag, (dark, light) in model["previews"].items():
        require(dark != light and dark not in remap and light not in remap, "Paire d’aperçus invalide")
        require(dark in model["files"] and light in model["files"], "Aperçus incomplets")
        # Both signed URLs share a cache identity. Change it if either theme changes.
        identity = dark
        if preview_format == "map-v3":
            identity += ":" + model["files"][dark] + ":" + model["files"][light]
        key = f"j/{refs[tag]}/{preview_format}-{uuid5(NAMESPACE_URL, identity)}"
        remap.update({dark: key, light: key + "-light"})
    files = {}
    for key, expected in model["files"].items():
        require(
            key.startswith(model["prefix"] + "/")
            and re.fullmatch("[A-Za-z0-9._/-]+", key)
            and ".." not in key,
            "Chemin invalide",
        )
        path = folder / "media" / key
        require(
            path.resolve().is_relative_to((folder / "media").resolve())
            and hashlib.sha256(path.read_bytes()).hexdigest() == expected,
            "Fichier modifié " + key,
        )
        files[remap.get(key, key)] = key
    require(len(files) == len(model["files"]) and set(remap) <= model["files"].keys(), "Aperçus incomplets")
    for t, values, tag in model["rows"]:
        if t == "journeys":
            values["preview_image"] = remap[model["previews"][tag][0]]
    return model, dict(source=digest, state=state, files=files, refs=refs)


def guard(sql, label):
    return (
        "DO $$ BEGIN IF NOT COALESCE(("
        + sql
        + "),false) THEN RAISE EXCEPTION 'campaign: "
        + label
        + "'; END IF; END $$;"
    )


def statement(model, plan):
    # Generate independent one-way hashes in memory. No reusable password,
    # account recovery address, device token, email job or push is provisioned.
    import bcrypt

    state, refs = plan["state"], plan["refs"]
    counts = Counter(t for t, _, _ in model["rows"])
    lock = ", ".join(["associations", "users", *EMPTY])
    out = [
        "BEGIN;",
        "SET LOCAL TIME ZONE 'UTC';",
        "SET LOCAL lock_timeout='2s';",
        "SET LOCAL statement_timeout='15s';",
        "SET LOCAL standard_conforming_strings=on;",
        "SET LOCAL idle_in_transaction_session_timeout='30s';",
        "LOCK TABLE " + lock + " IN SHARE ROW EXCLUSIVE MODE;",
        guard(f"SELECT ({snapshot()[:-1]})::jsonb={quote(state)}::jsonb", "target changed"),
    ]
    brand = dict(model["brand"], revision=state["revision"] + 1)
    out.append(
        f"UPDATE associations SET picture={quote(model['logo'])}, branding={quote(brand)} "
        f"WHERE id_association={refs['club']};"
    )
    next_id = state["next"].copy()
    for table, fields, tag in model["rows"]:
        values = resolve(fields, refs)
        if table == "users":
            require(
                values["scope"] == 1
                and values["email"].endswith(".example.invalid")
                and values["association"] == refs["club"],
                "Invalid demo membership",
            )
            hashed = bcrypt.hashpw(secrets.token_bytes(32), bcrypt.gensalt(rounds=10, prefix=b"2a"))
            values["password"] = b64encode(hashed).decode()
        if table == "notifications":
            values["data"]["notification_id"] = next_id[table]
        if table in PK:
            next_id[table] += 1
        columns = ",".join('"' + key + '"' for key in values)
        args = ",".join(map(quote, values.values()))
        out.append(f"INSERT INTO {table} ({columns}) VALUES ({args});")
    # Keep both the legacy participation pointer and the multi-stage history.
    out.append("""UPDATE event_participations p SET journey=(
        SELECT j.id_user_journey FROM users_journeys j
        WHERE j.event=p.event AND j."user"=p."user"
        ORDER BY j.created_at DESC LIMIT 1
    );""")
    for t, n in counts.items():
        out.append(guard(f"SELECT count(*)={n + int(t == 'users')} FROM {t}", t))
    for t, n in next_id.items():
        out.append(guard(f"{sequence(t)}={n}", t + " sequence"))
    out += [
        guard("NOT EXISTS(SELECT 1 FROM notification_outbox)", "outbox"),
        guard(
            "NOT EXISTS(SELECT 1 FROM events e WHERE (SELECT count(*) FROM event_journey_steps s "
            "WHERE s.event=e.id_event AND s.is_current)<>1)",
            "active stages",
        ),
        guard(
            "NOT EXISTS(SELECT 1 FROM users_journeys j JOIN rider_bikes b ON b.id=j.rider_bike "
            "WHERE b.owner<>j.\"user\" OR (j.rider_outline::jsonb->>'id')::integer<>j.id_user_journey)",
            "garage",
        ),
        guard(
            "NOT EXISTS(SELECT 1 FROM expenses x WHERE split IS NOT NULL AND "
            "(SELECT sum((s->>'amount')::int) FROM jsonb_array_elements(x.split::jsonb->'shares') s)"
            " IS DISTINCT FROM x.amount)",
            "expense shares",
        ),
        guard(
            "EXISTS(SELECT 1 FROM events WHERE status=2 AND start_date_time<=now() AND end_date_time>now())",
            "outdated campaign",
        ),
        "COMMIT;",
    ]
    return "\n".join(out)


def psql(source):
    result = subprocess.run(
        ["psql", "-X", "-qAt", "-v", "ON_ERROR_STOP=1"], input=source, text=True, capture_output=True
    )
    # Never echo the failing statement, which can include a login verifier.
    require(result.returncode == 0, "Import interrompu. Revérifier la cible et la version du schéma.")
    return result.stdout.strip()


def stage(folder, plan):
    target = folder / "storage"
    for key, source in plan["files"].items():
        dst = target / key
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.hardlink_to(folder / "media" / source)
    (folder / "plan.json").write_text(json.dumps(plan, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("folder", type=Path)
    cli.add_argument("--commit", action="store_true", help="After storage upload and verification only")
    args = cli.parse_args()
    state = checked_snapshot(psql)
    data, plan = prepare(args.folder, state)
    if args.commit:
        require(json.loads((args.folder / "plan.json").read_text()) == plan, "Cible ou données modifiées")
        psql(statement(data, plan))
        print("Campagne installée.")
    else:
        stage(args.folder, plan)
        print(len(plan["files"]), "fichiers à synchroniser depuis storage/ avant validation.")
