//
//  Technology.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation

/// Categoría de una tecnología del banco. El `rawValue` no se guarda en Firebase; es solo para agrupar.
nonisolated enum TechnologyCategory: String, CaseIterable, Sendable {
    case ios
    case mobile
    case web
    case backend
    case data
    case tools

    var title: String {
        switch self {
        case .ios: return "iOS"
        case .mobile: return "Móvil multiplataforma"
        case .web: return "Web"
        case .backend: return "Backend"
        case .data: return "Datos"
        case .tools: return "APIs y herramientas"
        }
    }
}

/// Tecnología del banco fijo de DevTándem.
/// - `id`: clave estable que se guarda en Firebase (en los perfiles y en el `techStack` de los proyectos).
///   Cumple `^[a-z0-9+_-]{1,30}$`: sin `.` ni `#`, que Realtime Database prohíbe en las claves.
/// - `name`: nombre canónico para la UI.
/// - `aliases`: otras formas en que el usuario puede escribirla.
nonisolated struct Technology: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let category: TechnologyCategory
    let aliases: [String]

    var isIOS: Bool { category == .ios }
}

/// Banco de tecnologías y su búsqueda. Es una lista fija: no se acepta texto fuera del banco.
///
/// `firebase/generate_database_rules.py` lee los ids de `all`: cada tecnología va en **una sola línea**
/// con el formato `Technology(id: "…", name: "…", category: .…, aliases: […])`.
nonisolated enum TechnologyBank {

    static let all: [Technology] = [
        // iOS
        Technology(id: "swift", name: "Swift", category: .ios, aliases: []),
        Technology(id: "swiftui", name: "SwiftUI", category: .ios, aliases: []),
        Technology(id: "uikit", name: "UIKit", category: .ios, aliases: []),
        Technology(id: "objective-c", name: "Objective-C", category: .ios, aliases: ["objc", "obj-c"]),
        Technology(id: "coredata", name: "CoreData", category: .ios, aliases: []),
        Technology(id: "swiftdata", name: "SwiftData", category: .ios, aliases: []),
        Technology(id: "combine", name: "Combine", category: .ios, aliases: []),
        Technology(id: "xctest", name: "XCTest", category: .ios, aliases: []),
        // Móvil multiplataforma
        Technology(id: "kotlin", name: "Kotlin", category: .mobile, aliases: []),
        Technology(id: "flutter", name: "Flutter", category: .mobile, aliases: []),
        Technology(id: "dart", name: "Dart", category: .mobile, aliases: []),
        Technology(id: "react-native", name: "React Native", category: .mobile, aliases: ["rn"]),
        Technology(id: "jetpack-compose", name: "Jetpack Compose", category: .mobile, aliases: ["compose"]),
        // Web
        Technology(id: "javascript", name: "JavaScript", category: .web, aliases: ["js"]),
        Technology(id: "typescript", name: "TypeScript", category: .web, aliases: ["ts"]),
        Technology(id: "react", name: "React", category: .web, aliases: ["reactjs"]),
        Technology(id: "angular", name: "Angular", category: .web, aliases: []),
        Technology(id: "vue", name: "Vue", category: .web, aliases: ["vuejs"]),
        Technology(id: "html", name: "HTML", category: .web, aliases: ["html5"]),
        Technology(id: "css", name: "CSS", category: .web, aliases: ["css3"]),
        // Backend
        Technology(id: "nodejs", name: "Node.js", category: .backend, aliases: ["node"]),
        Technology(id: "php", name: "PHP", category: .backend, aliases: []),
        Technology(id: "laravel", name: "Laravel", category: .backend, aliases: []),
        Technology(id: "java", name: "Java", category: .backend, aliases: []),
        Technology(id: "spring", name: "Spring Boot", category: .backend, aliases: ["spring"]),
        Technology(id: "python", name: "Python", category: .backend, aliases: []),
        Technology(id: "django", name: "Django", category: .backend, aliases: []),
        Technology(id: "cpp", name: "C++", category: .backend, aliases: ["cpp"]),
        Technology(id: "csharp", name: "C#", category: .backend, aliases: ["csharp", "c sharp"]),
        Technology(id: "dotnet", name: ".NET", category: .backend, aliases: ["dotnet", "net"]),
        Technology(id: "go", name: "Go", category: .backend, aliases: ["golang"]),
        Technology(id: "ruby", name: "Ruby", category: .backend, aliases: []),
        Technology(id: "rails", name: "Ruby on Rails", category: .backend, aliases: ["rails", "ror"]),
        // Datos
        Technology(id: "sql", name: "SQL", category: .data, aliases: []),
        Technology(id: "postgresql", name: "PostgreSQL", category: .data, aliases: ["postgres"]),
        Technology(id: "mysql", name: "MySQL", category: .data, aliases: []),
        Technology(id: "mongodb", name: "MongoDB", category: .data, aliases: ["mongo"]),
        Technology(id: "firebase", name: "Firebase", category: .data, aliases: []),
        // APIs y herramientas
        Technology(id: "rest-api", name: "REST API", category: .tools, aliases: ["rest", "api rest"]),
        Technology(id: "github-api", name: "GitHub API", category: .tools, aliases: ["api de github"]),
        Technology(id: "graphql", name: "GraphQL", category: .tools, aliases: []),
        Technology(id: "git", name: "Git", category: .tools, aliases: []),
        Technology(id: "docker", name: "Docker", category: .tools, aliases: []),
    ]

    /// Ids de las tecnologías iOS. Todo proyecto debe incluir al menos una.
    static let iosIDs: Set<String> = Set(all.filter(\.isIOS).map(\.id))

    private static let byID: [String: Technology] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Clave de comparación de cada forma aceptada (id, nombre y alias) → tecnología.
    private static let byLookupKey: [String: Technology] = {
        var keys: [String: Technology] = [:]
        for technology in all {
            for form in [technology.id, technology.name] + technology.aliases {
                let key = lookupKey(form)
                // Si dos tecnologías compartieran una forma, gana la primera del banco.
                if keys[key] == nil {
                    keys[key] = technology
                }
            }
        }
        return keys
    }()

    static func technology(id: String) -> Technology? {
        byID[id]
    }

    /// Tecnología que corresponde al texto escrito por el usuario (id, nombre o alias),
    /// sin distinguir mayúsculas, tildes, espacios, puntos ni guiones: "node.js", "Node JS" y "nodejs"
    /// dan Node.js. Devuelve nil si no está en el banco.
    static func resolve(_ text: String) -> Technology? {
        let key = lookupKey(text)
        guard !key.isEmpty else { return nil }
        return byLookupKey[key]
    }

    /// Tecnologías cuyo nombre (o alguna de sus palabras), id o alias empieza con `prefix`,
    /// sin distinguir mayúsculas ni tildes. "sw" → Swift, SwiftUI, SwiftData. Respeta el orden del banco.
    static func search(prefix: String) -> [Technology] {
        let query = folded(prefix).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let compactQuery = lookupKey(prefix)
        return all.filter { technology in
            let forms = [technology.name, technology.id] + technology.aliases
            return forms.contains { form in
                let foldedForm = folded(form)
                if foldedForm.hasPrefix(query) { return true }
                if foldedForm.split(separator: " ").contains(where: { $0.hasPrefix(query) }) { return true }
                return !compactQuery.isEmpty && lookupKey(form).hasPrefix(compactQuery)
            }
        }
    }

    /// Sugerencias para un texto que no está en el banco: tecnologías que empiezan con sus dos primeras letras.
    static func suggestions(for text: String, limit: Int = 3) -> [Technology] {
        let key = lookupKey(text)
        guard !key.isEmpty else { return [] }
        return Array(search(prefix: String(key.prefix(2))).prefix(limit))
    }

    /// Nombres para mostrar de una lista guardada: cada id (o nombre antiguo) se cambia por su nombre
    /// canónico ("nodejs" → "Node.js"); lo que no está en el banco se muestra tal cual.
    static func displayNames(_ values: [String]) -> [String] {
        values.map { resolve($0)?.name ?? $0 }
    }

    /// Ordena ids según el orden del banco (los desconocidos quedan al final, en su orden).
    static func sortedIDs<S: Sequence>(_ ids: S) -> [String] where S.Element == String {
        let order = Dictionary(uniqueKeysWithValues: all.enumerated().map { ($1.id, $0) })
        return ids.enumerated()
            .sorted { lhs, rhs in
                let left = order[lhs.element] ?? Int.max
                let right = order[rhs.element] ?? Int.max
                return left != right ? left < right : lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    // MARK: - Normalización

    /// Minúsculas y sin tildes.
    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }

    /// Forma compacta para comparar: sin tildes, en minúsculas y sin espacios, puntos, guiones ni guiones bajos.
    /// Conserva `+` y `#` para distinguir C, C++ y C#.
    private static func lookupKey(_ text: String) -> String {
        folded(text).filter { !$0.isWhitespace && $0 != "." && $0 != "-" && $0 != "_" }
    }
}
