#!/usr/bin/env python3
"""Genera firebase/database.rules.json (reglas de Realtime Database de DevTándem).

Los valores permitidos de cada opción se leen de los enums de Swift
(DevTandem/Models/ProfileOptions.swift, UserRole.swift y Project.swift), no se escriben a mano.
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

# Proyectos (deben coincidir con ProjectLimits y ProjectQueries).
MAX_PROJECT_TITLE = 80
MAX_PROJECT_DESCRIPTION = 1000
MAX_PROJECT_TECHNOLOGIES = 10
MAX_MILESTONES = 5
MAX_MILESTONE_TITLE = 80
MAX_MILESTONE_DESCRIPTION = 500
MIN_AMOUNT = 50
MAX_AMOUNT = 20000
MAX_OPEN_PROJECTS = 50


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


def projects_rules(project_status: list, escrow_status: list) -> dict:
    reject_others = {".validate": False}
    is_junior = role_of_author("junior")
    is_client = role_of_author("client")

    create = (
        "(!data.exists()"
        f" && {is_client}"
        " && newData.child('clientId').val() == auth.uid"
        " && newData.child('status').val() == 'open'"
        " && !newData.hasChild('juniorId') && !newData.hasChild('juniorName') && !newData.hasChild('takenAt')"
        " && newData.child('clientName').val() == root.child('users/' + auth.uid + '/name').val()"
        " && newData.child('company').val() == root.child('users/' + auth.uid + '/client/company').val())"
    )
    take = (
        "(data.exists()"
        " && data.child('status').val() == 'open'"
        f" && {is_junior}"
        " && newData.child('status').val() == 'inProgress'"
        " && newData.child('juniorId').val() == auth.uid"
        " && newData.child('juniorName').val() == root.child('users/' + auth.uid + '/name').val())"
    )

    technology_indexes = [str(index) for index in range(MAX_PROJECT_TECHNOLOGIES)]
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
            # Al crear, todo hito empieza en custodia. Los cambios de estado llegan en la Sección 4.
            "status": {
                ".validate": one_of(escrow_status)
                + f" && ((!{PROJECT_EXISTED} && newData.val() == 'funded')"
                f" || ({PROJECT_EXISTED} && newData.val() == data.val()))"
            },
            "$other": reject_others,
        }

    return {
        # Reglas basadas en consultas: solo se permiten estas tres (ver ProjectQueries.swift).
        ".read": (
            "auth != null && ("
            "(query.orderByChild == 'clientId' && query.equalTo == auth.uid)"
            " || (query.orderByChild == 'status' && query.equalTo == 'open'"
            f" && query.limitToFirst != null && query.limitToFirst <= {MAX_OPEN_PROJECTS} && {is_junior})"
            " || (query.orderByChild == 'juniorId' && query.equalTo == auth.uid))"
        ),
        ".indexOn": ["clientId", "status", "juniorId"],
        "$projectId": {
            ".read": (
                "auth != null && (data.child('clientId').val() == auth.uid"
                " || data.child('juniorId').val() == auth.uid"
                f" || (data.child('status').val() == 'open' && {is_junior}))"
            ),
            # Solo dos caminos: el cliente crea, o un junior toma un proyecto abierto. Nadie borra.
            ".write": f"auth != null && newData.exists() && ({create} || {take})",
            ".validate": (
                "newData.hasChildren(['clientId', 'clientName', 'company', 'title', 'description',"
                " 'technologies', 'status', 'createdAt', 'milestones'])"
                " && (newData.child('status').val() == 'open' || newData.hasChildren(['juniorId', 'juniorName', 'takenAt']))"
                " && (!data.hasChild('juniorId') || newData.hasChild('juniorId'))"
                " && (!data.hasChild('juniorName') || newData.hasChild('juniorName'))"
                " && (!data.hasChild('takenAt') || newData.hasChild('takenAt'))"
            ),
            "clientId": {".validate": immutable("newData.isString()")},
            "clientName": {".validate": immutable(project_text(1, MAX_NAME))},
            "company": {".validate": immutable(project_text(1, MAX_COMPANY))},
            "title": {".validate": immutable(project_text(1, MAX_PROJECT_TITLE))},
            "description": {".validate": immutable(project_text(1, MAX_PROJECT_DESCRIPTION))},
            "technologies": {
                ".validate": (
                    f"newData.hasChild('0') && !newData.hasChild('{MAX_PROJECT_TECHNOLOGIES}') && "
                    + same_children(technology_indexes)
                ),
                "$index": {".validate": immutable(text_up_to(MAX_TECHNOLOGY))},
            },
            "status": {
                ".validate": one_of(project_status)
                + f" && ((!{PROJECT_EXISTED} && newData.val() == 'open')"
                f" || ({PROJECT_EXISTED} && (newData.val() == data.val()"
                " || (data.val() == 'open' && newData.val() == 'inProgress'))))"
            },
            "createdAt": {
                ".validate": "newData.isNumber() && ((!data.exists() && newData.val() == now)"
                " || (data.exists() && newData.val() == data.val()))"
            },
            "juniorId": {
                ".validate": "newData.isString() && ((!data.exists() && newData.val() == auth.uid)"
                " || (data.exists() && newData.val() == data.val()))"
            },
            "juniorName": {
                ".validate": f"{project_text(1, MAX_NAME)}"
                " && ((!data.exists() && newData.val() == root.child('users/' + auth.uid + '/name').val())"
                " || (data.exists() && newData.val() == data.val()))"
            },
            "takenAt": {
                ".validate": "newData.isNumber() && ((!data.exists() && newData.val() == now)"
                " || (data.exists() && newData.val() == data.val()))"
            },
            "milestones": milestone_rules,
            "$other": reject_others,
        },
    }


def build_rules(options: dict, roles: list, project_enums: dict) -> dict:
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
                    },
                    "role": {
                        ".validate": one_of(roles) + " && (!data.exists() || newData.val() == data.val())"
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
                        "inviteCode": {
                            ".validate": text_up_to(MAX_INVITE_CODE)
                            + " && newData.val().matches(/^[A-Z0-9_-]+$/)"
                            + " && root.child('inviteCodes/' + newData.val()).val() == true"
                        },
                        "availability": {".validate": one_of(options["ReviewAvailability"])},
                        "$other": reject_others,
                    },
                    "$other": reject_others,
                }
            },
            "projects": projects_rules(project_enums["ProjectStatus"], project_enums["EscrowStatus"]),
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

    rules = build_rules(options, roles, project_enums)
    OUTPUT.write_text(json.dumps(rules, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Reglas escritas en {OUTPUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
