#!/usr/bin/env python3
"""Genera firebase/database.rules.json (reglas de Realtime Database de DevTándem).

Los valores permitidos de cada opción se leen de los enums de Swift
(DevTandem/Models/ProfileOptions.swift, UserRole.swift y Project.swift) y los ids del banco de
tecnologías de DevTandem/Models/Technology.swift; no se escriben a mano.
Los límites coinciden con FieldValidators.swift y ProjectLimits (ProjectForm.swift), y las
consultas permitidas en /projects con ProjectQueries.swift; DatabaseRulesTests comprueba todo.

Uso, desde la raíz del repositorio:
    python3 firebase/generate_database_rules.py
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MODELS = ROOT / "DevTandem" / "Models"
OUTPUT = ROOT / "firebase" / "database.rules.json"

# Límites (deben coincidir con DevTandem/Validation/FieldValidators.swift).
MAX_NAME = 80
MAX_EMAIL = 254
MAX_COMPANY = 100
MAX_TECHNOLOGIES = 15
MAX_TECHNOLOGY = 30
MAX_INVITE_CODE = 40
GITHUB_PREFIX = "https://github.com/"
MAX_GITHUB_USERNAME = 39
# Foto de perfil (debe coincidir con DevTandem/Models/ProfilePhoto.swift): JPEG de hasta 30 KB en base64.
MAX_PHOTO_BYTES = 30 * 1024
MAX_PHOTO_BASE64 = (MAX_PHOTO_BYTES + 2) // 3 * 4
JPEG_BASE64_PREFIX = "/9j/"
# Después de crear el perfil, el valor no cambia (correo, rol, createdAt y código de invitación).
UNCHANGED_AFTER_CREATE = "(!data.exists() || newData.val() == data.val())"

# Proyectos (deben coincidir con ProjectLimits y ProjectQueries).
MAX_PROJECT_TITLE = 80
MAX_PROJECT_DESCRIPTION = 1000
MAX_MILESTONES = 5
MAX_MILESTONE_TITLE = 80
MAX_MILESTONE_DESCRIPTION = 500
MIN_AMOUNT = 50
MAX_AMOUNT = 20000
MAX_QUERY_RESULTS = 50
MAX_TECH_STACK = 8
# Formato de un id del banco: sin '.' ni '#', que Realtime Database prohíbe en las claves.
TECH_ID_PATTERN = r"[a-z0-9+_-]{1,30}"


def read_enum_cases(path: Path) -> dict:
    """Devuelve {NombreDelEnum: [rawValue, ...]} para los enums `enum X: String` del archivo.

    Solo admite enums cuyos rawValue son el nombre del caso (sin `= "..."`), que es la
    convención del proyecto; si encuentra otra cosa, se detiene con un error.
    """
    source = path.read_text(encoding="utf-8")
    enums = {}
    for match in re.finditer(r"enum\s+(\w+)\s*:\s*String\b[^{]*\{(.*?)\n\s*var\s+title", source, re.S):
        name, body = match.group(1), match.group(2)
        cases = []
        for line in re.findall(r"^\s*case\s+(.+)$", body, re.M):
            for token in line.split(","):
                token = token.strip()
                if not re.fullmatch(r"[A-Za-z][A-Za-z0-9]*", token):
                    sys.exit(f"Caso no soportado en {name}: {token!r} (¿tiene rawValue explícito?)")
                cases.append(token)
        if not cases:
            sys.exit(f"No se encontraron casos en {name}")
        enums[name] = cases
    return enums


def read_technologies(path: Path) -> tuple:
    """Devuelve (ids, ids_ios) del banco `TechnologyBank.all`, en su orden.

    Cada tecnología va en una línea `Technology(id: "…", name: "…", category: .…, aliases: […])`.
    """
    source = path.read_text(encoding="utf-8")
    entries = re.findall(r'Technology\(id:\s*"([^"]+)",\s*name:\s*"[^"]*",\s*category:\s*\.(\w+)', source)
    if not entries:
        sys.exit(f"No se encontraron tecnologías en {path}")
    ids = [identifier for identifier, _ in entries]
    for identifier in ids:
        if not re.fullmatch(TECH_ID_PATTERN, identifier):
            sys.exit(f"Id de tecnología inválido para una clave de Firebase: {identifier!r}")
    if len(set(ids)) != len(ids):
        sys.exit("Hay ids de tecnología repetidos en el banco")
    ios = [identifier for identifier, category in entries if category == "ios"]
    if not ios:
        sys.exit("El banco no tiene tecnologías iOS")
    return ids, ios


def one_of(values: list) -> str:
    """Expresión que exige un string igual a uno de los valores."""
    return "newData.isString() && newData.val().matches(/^(" + "|".join(values) + ")$/)"


def text_up_to(maximum: int) -> str:
    return f"newData.isString() && newData.val().length > 0 && newData.val().length <= {maximum}"


def technologies_rule() -> dict:
    # Los arrays se guardan con claves "0", "1", ...: al menos el "0" y nunca el índice del máximo.
    return {
        ".validate": f"newData.hasChild('0') && !newData.hasChild('{MAX_TECHNOLOGIES}')",
        "$index": {".validate": text_up_to(MAX_TECHNOLOGY)},
    }


def github_rule() -> str:
    username = f"newData.val().replace('{GITHUB_PREFIX}', '')"
    return (
        f"newData.isString() && newData.val().beginsWith('{GITHUB_PREFIX}')"
        f" && newData.val().length <= {len(GITHUB_PREFIX) + MAX_GITHUB_USERNAME}"
        # replace() borra todas las apariciones: comparar largos asegura que el prefijo esté una sola vez.
        f" && {username}.length == newData.val().length - {len(GITHUB_PREFIX)}"
        f" && !newData.val().contains('--')"
        f" && ({username}.matches(/^[A-Za-z0-9]$/)"
        f" || {username}.matches(/^[A-Za-z0-9][A-Za-z0-9-]*[A-Za-z0-9]$/))"
    )


def role_block_rule(roles: list) -> str:
    """El perfil tiene los campos comunes y exactamente el bloque de su rol."""
    alternatives = []
    for role in roles:
        others = [other for other in roles if other != role]
        parts = [f"newData.child('role').val() == '{role}'", f"newData.hasChild('{role}')"]
        parts += [f"!newData.hasChild('{other}')" for other in others]
        alternatives.append("(" + " && ".join(parts) + ")")
    return "newData.hasChildren(['name', 'email', 'role', 'createdAt']) && (" + " || ".join(alternatives) + ")"


def role_of_author(role: str) -> str:
    """El autor de la escritura tiene ese rol en su perfil."""
    return f"root.child('users/' + auth.uid + '/role').val() == '{role}'"


# El proyecto ya existía antes de esta escritura (root es el estado anterior).
PROJECT_EXISTED = "root.child('projects/' + $projectId).exists()"


def immutable(expression: str) -> str:
    """Al crear vale lo que diga `expression`; después, el valor no puede cambiar."""
    return f"{expression} && (!{PROJECT_EXISTED} || newData.val() == data.val())"


def same_children(names: list) -> str:
    """Después de crear, no se agregan ni quitan hijos (.validate no corre al borrar una hoja)."""
    checks = " && ".join(f"newData.hasChild('{name}') == data.hasChild('{name}')" for name in names)
    return f"(!{PROJECT_EXISTED} || ({checks}))"


def project_text(minimum: int, maximum: int) -> str:
    return f"newData.isString() && newData.val().length >= {minimum} && newData.val().length <= {maximum}"


def tech_stack_rules(technology_ids: list, ios_ids: list) -> dict:
    """Stack `{techId: true}`: solo ids del banco, de 1 a MAX_TECH_STACK, con al menos uno iOS.

    Las reglas no tienen una función para contar hijos: se cuenta con el operador ternario
    sobre cada id del banco.
    """
    count = " + ".join(f"(newData.hasChild('{identifier}') ? 1 : 0)" for identifier in technology_ids)
    has_ios = " || ".join(f"newData.hasChild('{identifier}')" for identifier in ios_ids)
    unchanged = " && ".join(
        f"newData.hasChild('{identifier}') == data.hasChild('{identifier}')" for identifier in technology_ids
    )
    rules = {
        ".validate": (
            f"({count}) >= 1 && ({count}) <= {MAX_TECH_STACK}"
            f" && ({has_ios})"
            # Una vez definido, el stack no cambia (.validate no corre al borrar una hoja).
            f" && (!data.exists() || ({unchanged}))"
        ),
        "$other": {".validate": False},
    }
    for identifier in technology_ids:
        rules[identifier] = {".validate": "newData.isBoolean() && newData.val() == true"}
    return rules


def projects_rules(project_status: list, escrow_status: list, technology_ids: list, ios_ids: list) -> dict:
    reject_others = {".validate": False}
    is_client = role_of_author("client")
    is_mentor = role_of_author("mentor")
    is_junior = role_of_author("junior")
    author_name = "root.child('users/' + auth.uid + '/name').val()"

    # Una regla por transición del flujo: crear (cliente), evaluar (mentor) y tomar (junior).
    create = (
        "(!data.exists()"
        f" && {is_client}"
        " && newData.child('clientId').val() == auth.uid"
        " && newData.child('status').val() == 'open'"
        " && !newData.hasChild('mentorId') && !newData.hasChild('mentorName') && !newData.hasChild('techStack')"
        " && !newData.hasChild('juniorId') && !newData.hasChild('juniorName') && !newData.hasChild('takenAt')"
        f" && newData.child('clientName').val() == {author_name}"
        " && newData.child('company').val() == root.child('users/' + auth.uid + '/client/company').val())"
    )
    evaluate = (
        "(data.exists()"
        " && data.child('status').val() == 'open'"
        f" && {is_mentor}"
        " && newData.child('status').val() == 'evaluated'"
        " && newData.child('mentorId').val() == auth.uid"
        f" && newData.child('mentorName').val() == {author_name}"
        " && newData.hasChild('techStack')"
        " && !newData.hasChild('juniorId'))"
    )
    take = (
        "(data.exists()"
        " && data.child('status').val() == 'evaluated'"
        f" && {is_junior}"
        " && newData.child('status').val() == 'inProgress'"
        " && newData.child('juniorId').val() == auth.uid"
        f" && newData.child('juniorName').val() == {author_name})"
    )

    milestone_keys = [f"m{number}" for number in range(1, MAX_MILESTONES + 1)]

    milestone_rules = {
        ".validate": "newData.hasChildren(['m1']) && " + same_children(milestone_keys),
        "$other": reject_others,
    }
    for number, key in enumerate(milestone_keys, start=1):
        contiguous = "" if number == 1 else f" && newData.parent().hasChild('m{number - 1}')"
        milestone_rules[key] = {
            ".validate": "newData.hasChildren(['title', 'description', 'amount', 'status'])" + contiguous,
            "title": {".validate": immutable(project_text(1, MAX_MILESTONE_TITLE))},
            "description": {".validate": immutable(project_text(0, MAX_MILESTONE_DESCRIPTION))},
            "amount": {
                ".validate": immutable(
                    f"newData.isNumber() && newData.val() % 1 == 0"
                    f" && newData.val() >= {MIN_AMOUNT} && newData.val() <= {MAX_AMOUNT}"
                )
            },
            # Al crear, todo hito empieza en custodia. Los cambios de estado llegan con la entrega de hitos.
            "status": {
                ".validate": one_of(escrow_status)
                + f" && ((!{PROJECT_EXISTED} && newData.val() == 'funded')"
                f" || ({PROJECT_EXISTED} && newData.val() == data.val()))"
            },
            "$other": reject_others,
        }

    def written_once(expression: str) -> str:
        """Se escribe una sola vez con `expression` y después no cambia."""
        return f"(!data.exists() && {expression}) || (data.exists() && newData.val() == data.val())"

    def query(field: str, value: str, extra: str = "") -> str:
        """Consulta permitida: campo, valor exacto y límite (y una condición extra, como el rol)."""
        condition = (
            f"query.orderByChild == '{field}' && query.equalTo == {value}"
            f" && query.limitToFirst != null && query.limitToFirst <= {MAX_QUERY_RESULTS}"
        )
        return f"({condition}{' && ' + extra if extra else ''})"

    allowed_queries = [
        query("clientId", "auth.uid"),
        query("status", "'open'", is_mentor),
        query("mentorId", "auth.uid"),
        query("status", "'evaluated'", is_junior),
        query("juniorId", "auth.uid"),
    ]

    return {
        # Reglas basadas en consultas: solo se permiten las de ProjectQueries.swift.
        ".read": "auth != null && (" + " || ".join(allowed_queries) + ")",
        ".indexOn": ["clientId", "status", "mentorId", "juniorId"],
        "$projectId": {
            ".read": (
                "auth != null && (data.child('clientId').val() == auth.uid"
                " || data.child('mentorId').val() == auth.uid"
                " || data.child('juniorId').val() == auth.uid"
                f" || (data.child('status').val() == 'open' && {is_mentor})"
                f" || (data.child('status').val() == 'evaluated' && {is_junior}))"
            ),
            # Solo tres caminos: el cliente crea, un mentor evalúa y un junior toma. Nadie borra.
            ".write": f"auth != null && newData.exists() && ({create} || {evaluate} || {take})",
            ".validate": (
                "newData.hasChildren(['clientId', 'clientName', 'company', 'title', 'description',"
                " 'status', 'createdAt', 'milestones'])"
                " && (newData.child('status').val() == 'open' || newData.hasChildren(['mentorId', 'mentorName', 'techStack']))"
                " && (newData.child('status').val() == 'open' || newData.child('status').val() == 'evaluated'"
                " || newData.hasChildren(['juniorId', 'juniorName', 'takenAt']))"
                + "".join(
                    f" && (!data.hasChild('{field}') || newData.hasChild('{field}'))"
                    for field in ["mentorId", "mentorName", "techStack", "juniorId", "juniorName", "takenAt"]
                )
            ),
            "clientId": {".validate": immutable("newData.isString()")},
            "clientName": {".validate": immutable(project_text(1, MAX_NAME))},
            "company": {".validate": immutable(project_text(1, MAX_COMPANY))},
            "title": {".validate": immutable(project_text(1, MAX_PROJECT_TITLE))},
            "description": {".validate": immutable(project_text(1, MAX_PROJECT_DESCRIPTION))},
            "status": {
                ".validate": one_of(project_status)
                + f" && ((!{PROJECT_EXISTED} && newData.val() == 'open')"
                f" || ({PROJECT_EXISTED} && (newData.val() == data.val()"
                " || (data.val() == 'open' && newData.val() == 'evaluated')"
                " || (data.val() == 'evaluated' && newData.val() == 'inProgress'))))"
            },
            "createdAt": {".validate": "newData.isNumber() && (" + written_once("newData.val() == now") + ")"},
            "mentorId": {".validate": "newData.isString() && (" + written_once("newData.val() == auth.uid") + ")"},
            "mentorName": {
                ".validate": f"{project_text(1, MAX_NAME)} && (" + written_once(f"newData.val() == {author_name}") + ")"
            },
            "techStack": tech_stack_rules(technology_ids, ios_ids),
            "juniorId": {".validate": "newData.isString() && (" + written_once("newData.val() == auth.uid") + ")"},
            "juniorName": {
                ".validate": f"{project_text(1, MAX_NAME)} && (" + written_once(f"newData.val() == {author_name}") + ")"
            },
            "takenAt": {".validate": "newData.isNumber() && (" + written_once("newData.val() == now") + ")"},
            "milestones": milestone_rules,
            "$other": reject_others,
        },
    }


def build_rules(options: dict, roles: list, project_enums: dict, technologies: tuple) -> dict:
    reject_others = {".validate": False}
    return {
        "rules": {
            ".read": False,
            ".write": False,
            "inviteCodes": {
                ".read": False,
                ".write": False,
            },
            "users": {
                "$uid": {
                    ".read": "auth != null && auth.uid == $uid",
                    # newData.exists(): los clientes no pueden borrar su perfil (.validate no se evalúa al borrar).
                    ".write": "auth != null && auth.uid == $uid && newData.exists()",
                    ".validate": role_block_rule(roles),
                    "name": {".validate": text_up_to(MAX_NAME)},
                    "email": {
                        ".validate": f"newData.isString() && newData.val().length <= {MAX_EMAIL}"
                        " && newData.val().matches(/^[a-z0-9._%+-]+@[a-z0-9.-]+\\.[a-z][a-z]+$/)"
                        f" && {UNCHANGED_AFTER_CREATE}"
                    },
                    "role": {
                        ".validate": one_of(roles) + f" && {UNCHANGED_AFTER_CREATE}"
                    },
                    # Foto opcional: miniatura JPEG en base64. Quitarla (borrar el hijo) siempre se permite.
                    "photoBase64": {
                        ".validate": f"newData.isString() && newData.val().beginsWith('{JPEG_BASE64_PREFIX}')"
                        f" && newData.val().length <= {MAX_PHOTO_BASE64}"
                    },
                    "createdAt": {
                        ".validate": "newData.isNumber() && ((!data.exists() && newData.val() == now)"
                        " || (data.exists() && newData.val() == data.val()))"
                    },
                    "client": {
                        ".validate": "newData.hasChildren(['company', 'industry', 'projectType'])",
                        "company": {".validate": text_up_to(MAX_COMPANY)},
                        "industry": {".validate": one_of(options["ClientIndustry"])},
                        "projectType": {".validate": one_of(options["ProjectType"])},
                        "companySize": {".validate": one_of(options["CompanySize"])},
                        "$other": reject_others,
                    },
                    "junior": {
                        ".validate": "newData.hasChildren(['experience', 'technologies', 'githubURL'])",
                        "experience": {".validate": one_of(options["JuniorExperience"])},
                        "technologies": technologies_rule(),
                        "githubURL": {".validate": github_rule()},
                        "availability": {".validate": one_of(options["WeeklyAvailability"])},
                        "$other": reject_others,
                    },
                    "mentor": {
                        ".validate": "newData.hasChildren(['experience', 'technologies', 'githubURL', 'inviteCode'])",
                        "experience": {".validate": one_of(options["MentorExperience"])},
                        "technologies": technologies_rule(),
                        "githubURL": {".validate": github_rule()},
                        # Al crear el perfil se valida contra /inviteCodes; después no cambia
                        # (así un mentor puede editar su perfil aunque su código se haya retirado).
                        "inviteCode": {
                            ".validate": "(!data.exists() && " + text_up_to(MAX_INVITE_CODE)
                            + " && newData.val().matches(/^[A-Z0-9_-]+$/)"
                            + " && root.child('inviteCodes/' + newData.val()).val() == true)"
                            + " || (data.exists() && newData.val() == data.val())"
                        },
                        "availability": {".validate": one_of(options["ReviewAvailability"])},
                        "$other": reject_others,
                    },
                    "$other": reject_others,
                }
            },
            "projects": projects_rules(
                project_enums["ProjectStatus"], project_enums["EscrowStatus"], technologies[0], technologies[1]
            ),
        }
    }


def main() -> None:
    options = read_enum_cases(MODELS / "ProfileOptions.swift")
    roles = read_enum_cases(MODELS / "UserRole.swift").get("UserRole")
    expected = {"ClientIndustry", "ProjectType", "CompanySize", "JuniorExperience",
                "WeeklyAvailability", "MentorExperience", "ReviewAvailability"}
    missing = expected - options.keys()
    if missing or not roles:
        sys.exit(f"Faltan enums: {sorted(missing) or 'UserRole'}")

    project_enums = read_enum_cases(MODELS / "Project.swift")
    missing_projects = {"ProjectStatus", "EscrowStatus"} - project_enums.keys()
    if missing_projects:
        sys.exit(f"Faltan enums: {sorted(missing_projects)}")

    technologies = read_technologies(MODELS / "Technology.swift")
    rules = build_rules(options, roles, project_enums, technologies)
    OUTPUT.write_text(json.dumps(rules, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Reglas escritas en {OUTPUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
