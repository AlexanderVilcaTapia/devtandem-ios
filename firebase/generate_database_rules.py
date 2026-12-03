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

# Proyectos, propuestas y postulaciones (deben coincidir con ProjectLimits y ProjectQueries).
MAX_PROJECT_TITLE = 80
MAX_PROJECT_DESCRIPTION = 1000
MIN_REFERENCE_BUDGET = 50
MAX_REFERENCE_BUDGET = 100000
MAX_MILESTONES = 5
MAX_MILESTONE_TITLE = 80
MIN_AMOUNT = 50
MAX_AMOUNT = 20000
MIN_DAYS = 1
MAX_DAYS = 365
MAX_PROPOSAL_MESSAGE = 1000
MAX_APPLICATION_MESSAGE = 500
MAX_QUERY_RESULTS = 50
MAX_TECH_STACK = 8
# Uid de Firebase Authentication: sin '/', para que no se pueda usar para navegar a otra ruta.
# Sin cuantificadores {n,m}, como el resto de las regex de estas reglas.
UID_PATTERN = r"/^[A-Za-z0-9_-]+$/"
MAX_UID = 128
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
    """Al crear el proyecto vale lo que diga `expression`; después, el valor no puede cambiar."""
    return f"{expression} && (!{PROJECT_EXISTED} || newData.val() == data.val())"


def written_once(expression: str) -> str:
    """Se escribe una sola vez con `expression` y después no cambia."""
    return f"((!data.exists() && {expression}) || (data.exists() && newData.val() == data.val()))"


def project_text(minimum: int, maximum: int) -> str:
    return f"newData.isString() && newData.val().length >= {minimum} && newData.val().length <= {maximum}"


def whole_number(minimum: int, maximum: int) -> str:
    """Número entero dentro del rango (los montos y los días no llevan decimales)."""
    return f"newData.isNumber() && newData.val() % 1 == 0 && newData.val() >= {minimum} && newData.val() <= {maximum}"


def uid_text() -> str:
    return f"newData.isString() && newData.val().length <= {MAX_UID} && newData.val().matches({UID_PATTERN})"


def parents(count: int) -> str:
    return "newData" + ".parent()" * count


def accepted_proposal(levels: int) -> str:
    """Propuesta aceptada, desde una regla que está `levels` niveles debajo de /projects/$projectId."""
    return f"root.child('proposals/' + $projectId + '/' + {parents(levels)}.child('mentorId').val())"


def application_of_chosen_junior(levels: int) -> str:
    """Postulación del junior elegido, desde una regla que está `levels` niveles debajo del proyecto."""
    return f"root.child('applications/' + $projectId + '/' + {parents(levels)}.child('juniorId').val())"


def tech_stack_rules(technology_ids: list, ios_ids: list, accepted_from: str = None) -> dict:
    """Stack `{techId: true}`: solo ids del banco, de 1 a MAX_TECH_STACK, con al menos uno iOS.

    Las reglas no tienen una función para contar hijos: se cuenta con el operador ternario
    sobre cada id del banco. En una propuesta el stack se puede editar; en el proyecto
    (`accepted_from` es la propuesta aceptada) se copia de la propuesta y ya no cambia.
    """
    if accepted_from:
        same_as_proposal = " && ".join(
            f"newData.hasChild('{identifier}') == {accepted_from}.child('techStack/{identifier}').exists()"
            for identifier in technology_ids
        )
        unchanged = " && ".join(
            f"newData.hasChild('{identifier}') == data.hasChild('{identifier}')" for identifier in technology_ids
        )
        # Al aceptar, exactamente los ids de la propuesta (que ya cumplió el conteo y la exigencia iOS);
        # después no cambia (.validate no corre al borrar una hoja).
        validate = f"(!data.exists() && {same_as_proposal}) || (data.exists() && {unchanged})"
    else:
        count = " + ".join(f"(newData.hasChild('{identifier}') ? 1 : 0)" for identifier in technology_ids)
        has_ios = " || ".join(f"newData.hasChild('{identifier}')" for identifier in ios_ids)
        validate = f"({count}) >= 1 && ({count}) <= {MAX_TECH_STACK} && ({has_ios})"
    rules = {".validate": validate, "$other": {".validate": False}}
    for identifier in technology_ids:
        rules[identifier] = {".validate": "newData.isBoolean() && newData.val() == true"}
    return rules


MILESTONE_FIELDS = ["title", "complexity", "estimatedDays", "amount"]


def milestone_field_rules(complexity: list) -> dict:
    return {
        "title": project_text(1, MAX_MILESTONE_TITLE),
        "complexity": one_of(complexity),
        "estimatedDays": whole_number(MIN_DAYS, MAX_DAYS),
        "amount": whole_number(MIN_AMOUNT, MAX_AMOUNT),
    }


def milestones_rules(complexity: list, escrow_status: list = None) -> dict:
    """Hitos m1…m5 sin huecos. Con `escrow_status` son los del proyecto: copia de la propuesta
    aceptada (campo por campo), con el pago en custodia, y ya no cambian."""
    keys = [f"m{number}" for number in range(1, MAX_MILESTONES + 1)]
    in_project = escrow_status is not None
    validate = "newData.hasChild('m1')"
    if in_project:
        proposal = accepted_proposal(1)
        same_keys = " && ".join(
            f"newData.hasChild('{key}') == {proposal}.child('milestones/{key}').exists()" for key in keys
        )
        unchanged = " && ".join(f"newData.hasChild('{key}') == data.hasChild('{key}')" for key in keys)
        validate += f" && ((!data.exists() && {same_keys}) || (data.exists() && {unchanged}))"
    rules = {".validate": validate, "$other": {".validate": False}}

    fields = milestone_field_rules(complexity)
    for number, key in enumerate(keys, start=1):
        required = MILESTONE_FIELDS + (["escrowStatus"] if in_project else [])
        contiguous = "" if number == 1 else f" && newData.parent().hasChild('m{number - 1}')"
        milestone = {
            ".validate": "newData.hasChildren([" + ", ".join(f"'{name}'" for name in required) + "])" + contiguous,
            "$other": {".validate": False},
        }
        for name, expression in fields.items():
            if in_project:
                copied = f"newData.val() == {accepted_proposal(3)}.child('milestones/{key}/{name}').val()"
                expression = f"{expression} && {written_once(copied)}"
            milestone[name] = {".validate": expression}
        if in_project:
            # Al aceptar, todo hito empieza en custodia. Los cambios de estado llegarán con la entrega de hitos.
            milestone["escrowStatus"] = {
                ".validate": one_of(escrow_status) + " && " + written_once("newData.val() == 'funded'")
            }
        rules[key] = milestone
    return rules


def sum_of_milestones(field: str) -> str:
    """Suma de un campo de los hitos de la propuesta, desde un hijo de la propuesta (m1 es obligatorio)."""
    terms = [f"newData.parent().child('milestones/m1/{field}').val()"]
    for number in range(2, MAX_MILESTONES + 1):
        path = f"newData.parent().child('milestones/m{number}/{field}')"
        terms.append(f"({path}.exists() ? {path}.val() : 0)")
    return " + ".join(terms)


def proposals_rules(technology_ids: list, ios_ids: list, complexity: list) -> dict:
    """/proposals/$projectId/$mentorId: una propuesta por senior y proyecto, editable mientras esté abierto."""
    author_name = "root.child('users/' + auth.uid + '/name').val()"
    project_is_open = "root.child('projects/' + $projectId + '/status').val() == 'open'"
    return {
        "$projectId": {
            # El cliente dueño del proyecto lee todas las propuestas (sin consultas: lee el nodo completo).
            ".read": "auth != null && root.child('projects/' + $projectId + '/clientId').val() == auth.uid",
            "$mentorId": {
                ".read": "auth != null && auth.uid == $mentorId",
                # Enviar, editar o retirar (borrar): solo el propio senior y mientras el proyecto siga abierto.
                # Cuando el cliente acepta, el proyecto deja de estar abierto y la propuesta queda fija.
                ".write": f"auth != null && auth.uid == $mentorId && {role_of_author('mentor')} && {project_is_open}",
                ".validate": "newData.hasChildren(['mentorName', 'message', 'techStack', 'milestones',"
                " 'price', 'totalDays', 'createdAt', 'updatedAt'])",
                "mentorName": {".validate": f"{project_text(1, MAX_NAME)} && newData.val() == {author_name}"},
                "message": {".validate": project_text(1, MAX_PROPOSAL_MESSAGE)},
                "techStack": tech_stack_rules(technology_ids, ios_ids),
                "milestones": milestones_rules(complexity),
                # El precio y los días totales no se escriben libremente: son la suma de los hitos.
                "price": {".validate": f"newData.isNumber() && newData.val() == {sum_of_milestones('amount')}"},
                "totalDays": {".validate": f"newData.isNumber() && newData.val() == {sum_of_milestones('estimatedDays')}"},
                "createdAt": {".validate": "newData.isNumber() && " + written_once("newData.val() == now")},
                "updatedAt": {".validate": "newData.isNumber() && newData.val() == now"},
                "$other": {".validate": False},
            },
        }
    }


def applications_rules(technology_ids: list) -> dict:
    """/applications/$projectId/$juniorId: una postulación por junior y proyecto con senior asignado."""
    author_name = "root.child('users/' + auth.uid + '/name').val()"
    project_is_evaluated = "root.child('projects/' + $projectId + '/status').val() == 'evaluated'"
    junior_profile = "root.child('users/' + auth.uid + '/junior"
    # El perfil guarda las tecnologías como array (claves "0", "1", …): la del snapshot debe estar en alguno.
    in_profile = " || ".join(
        f"{junior_profile}/technologies/{index}').val() == $techId" for index in range(MAX_TECHNOLOGIES)
    )
    # Los ids solo usan [a-z0-9+_-]: '+' es el único que tiene significado en una regex.
    bank = "|".join(identifier.replace("+", "\\+") for identifier in technology_ids)
    return {
        "$projectId": {
            # El senior asignado lee todas las postulaciones (sin consultas: lee el nodo completo).
            ".read": "auth != null && root.child('projects/' + $projectId + '/mentorId').val() == auth.uid",
            "$juniorId": {
                ".read": "auth != null && auth.uid == $juniorId",
                # Postular o retirarse (borrar): solo el propio junior y mientras el proyecto espere junior.
                ".write": f"auth != null && auth.uid == $juniorId && {role_of_author('junior')} && {project_is_evaluated}",
                ".validate": "newData.hasChildren(['juniorName', 'snapshot', 'createdAt'])",
                "juniorName": {".validate": f"{project_text(1, MAX_NAME)} && newData.val() == {author_name}"},
                "message": {".validate": project_text(1, MAX_APPLICATION_MESSAGE)},
                # Copia del perfil al postular: debe coincidir con el perfil guardado.
                "snapshot": {
                    ".validate": "newData.hasChildren(['technologies', 'experience', 'github'])",
                    "experience": {".validate": f"newData.isString() && newData.val() == {junior_profile}/experience').val()"},
                    "github": {".validate": f"newData.isString() && newData.val() == {junior_profile}/githubURL').val()"},
                    "technologies": {
                        ".validate": "newData.hasChildren()",
                        "$techId": {
                            ".validate": f"newData.isBoolean() && newData.val() == true"
                            f" && $techId.matches(/^({bank})$/) && ({in_profile})"
                        },
                    },
                    "$other": {".validate": False},
                },
                "createdAt": {".validate": "newData.isNumber() && " + written_once("newData.val() == now")},
                "$other": {".validate": False},
            },
        }
    }


def projects_rules(project_status: list, escrow_status: list, complexity: list,
                   technology_ids: list, ios_ids: list) -> dict:
    reject_others = {".validate": False}
    is_client = role_of_author("client")
    is_mentor = role_of_author("mentor")
    is_junior = role_of_author("junior")
    author_name = "root.child('users/' + auth.uid + '/name').val()"
    proposal_fields = ["mentorId", "mentorName", "techStack", "price", "milestones"]
    junior_fields = ["juniorId", "juniorName", "takenAt"]

    # Una regla por transición del flujo: crear (cliente), aceptar una propuesta (cliente dueño)
    # y elegir un junior entre los postulantes (senior asignado).
    create = (
        "(!data.exists()"
        f" && {is_client}"
        " && newData.child('clientId').val() == auth.uid"
        " && newData.child('status').val() == 'open'"
        + "".join(f" && !newData.hasChild('{field}')" for field in proposal_fields + junior_fields)
        + f" && newData.child('clientName').val() == {author_name}"
        " && newData.child('company').val() == root.child('users/' + auth.uid + '/client/company').val())"
    )
    # Los datos copiados (senior, stack, precio e hitos) se comparan con la propuesta en la regla de cada campo.
    accept = (
        "(data.exists()"
        " && data.child('status').val() == 'open'"
        " && data.child('clientId').val() == auth.uid"
        f" && {is_client}"
        " && newData.child('status').val() == 'evaluated'"
        f" && {accepted_proposal(0)}.exists()"
        + "".join(f" && !newData.hasChild('{field}')" for field in junior_fields)
        + ")"
    )
    # El nombre del junior se compara con su postulación en la regla de juniorName.
    select_junior = (
        "(data.exists()"
        " && data.child('status').val() == 'evaluated'"
        " && data.child('mentorId').val() == auth.uid"
        f" && {is_mentor}"
        " && newData.child('status').val() == 'inProgress'"
        f" && {application_of_chosen_junior(0)}.exists())"
    )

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
            # Solo tres caminos: el cliente crea, el cliente acepta una propuesta y el senior elige junior.
            # Nadie borra.
            ".write": f"auth != null && newData.exists() && ({create} || {accept} || {select_junior})",
            ".validate": (
                "newData.hasChildren(['clientId', 'clientName', 'company', 'title', 'description',"
                " 'referenceBudget', 'status', 'createdAt'])"
                " && (newData.child('status').val() == 'open' || newData.hasChildren(["
                + ", ".join(f"'{field}'" for field in proposal_fields) + "]))"
                " && (newData.child('status').val() == 'open' || newData.child('status').val() == 'evaluated'"
                " || newData.hasChildren([" + ", ".join(f"'{field}'" for field in junior_fields) + "]))"
                + "".join(
                    f" && (!data.hasChild('{field}') || newData.hasChild('{field}'))"
                    for field in proposal_fields + junior_fields
                )
            ),
            "clientId": {".validate": immutable("newData.isString()")},
            "clientName": {".validate": immutable(project_text(1, MAX_NAME))},
            "company": {".validate": immutable(project_text(1, MAX_COMPANY))},
            "title": {".validate": immutable(project_text(1, MAX_PROJECT_TITLE))},
            "description": {".validate": immutable(project_text(1, MAX_PROJECT_DESCRIPTION))},
            "referenceBudget": {".validate": immutable(whole_number(MIN_REFERENCE_BUDGET, MAX_REFERENCE_BUDGET))},
            "status": {
                ".validate": one_of(project_status)
                + f" && ((!{PROJECT_EXISTED} && newData.val() == 'open')"
                f" || ({PROJECT_EXISTED} && (newData.val() == data.val()"
                " || (data.val() == 'open' && newData.val() == 'evaluated')"
                " || (data.val() == 'evaluated' && newData.val() == 'inProgress'))))"
            },
            "createdAt": {".validate": "newData.isNumber() && " + written_once("newData.val() == now")},
            # Al aceptar se copian de la propuesta del senior elegido; después no cambian.
            "mentorId": {".validate": f"{uid_text()} && " + written_once("true")},
            "mentorName": {
                ".validate": f"{project_text(1, MAX_NAME)} && "
                + written_once(f"newData.val() == {accepted_proposal(1)}.child('mentorName').val()")
            },
            "techStack": tech_stack_rules(technology_ids, ios_ids, accepted_from=accepted_proposal(1)),
            "price": {
                ".validate": "newData.isNumber() && "
                + written_once(f"newData.val() == {accepted_proposal(1)}.child('price').val()")
            },
            "milestones": milestones_rules(complexity, escrow_status),
            # Al elegir se copian de la postulación del junior; después no cambian.
            "juniorId": {".validate": f"{uid_text()} && " + written_once("true")},
            "juniorName": {
                ".validate": f"{project_text(1, MAX_NAME)} && "
                + written_once(f"newData.val() == {application_of_chosen_junior(1)}.child('juniorName').val()")
            },
            "takenAt": {".validate": "newData.isNumber() && " + written_once("newData.val() == now")},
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
                project_enums["ProjectStatus"], project_enums["EscrowStatus"], project_enums["MilestoneComplexity"],
                technologies[0], technologies[1]
            ),
            "proposals": proposals_rules(technologies[0], technologies[1], project_enums["MilestoneComplexity"]),
            "applications": applications_rules(technologies[0]),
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
    missing_projects = {"ProjectStatus", "EscrowStatus", "MilestoneComplexity"} - project_enums.keys()
    if missing_projects:
        sys.exit(f"Faltan enums: {sorted(missing_projects)}")

    technologies = read_technologies(MODELS / "Technology.swift")
    rules = build_rules(options, roles, project_enums, technologies)
    OUTPUT.write_text(json.dumps(rules, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Reglas escritas en {OUTPUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
