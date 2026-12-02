//
//  ProjectRepository.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation
import FirebaseDatabase
import FirebaseSharedSwift
import os

/// Evento de una lista de proyectos en vivo.
nonisolated enum ProjectListEvent: Equatable, Sendable {
    /// Lista completa y actual, la más reciente primero.
    case loaded([Project])
    /// La lista no se pudo cargar. Con `.timeout` el listener sigue activo y puede llegar `.loaded` después.
    case failed(RemoteDataError)
}

/// Lectura y escritura de proyectos en `/projects`.
protocol ProjectRepository: AnyObject {
    /// Crea el proyecto y devuelve su id. `createdAt` lo pone el servidor.
    func create(_ record: ProjectRecord) async throws(RemoteDataError) -> String
    /// Lista en vivo de los proyectos de la consulta. El listener se quita al terminar el stream.
    func projects(matching query: ProjectQuery) -> AsyncStream<ProjectListEvent>
    /// El mentor se asigna un proyecto abierto y define su stack (ids del banco ya validados).
    /// Las reglas rechazan la escritura si el proyecto ya no está abierto.
    func evaluate(projectId: String, mentorId: String, mentorName: String, techStack: [String]) async throws(RemoteDataError)
    /// El junior toma un proyecto evaluado. Las reglas rechazan la escritura si ya no está evaluado.
    func take(projectId: String, juniorId: String, juniorName: String) async throws(RemoteDataError)
}

/// Implementación con Firebase Realtime Database.
final class RealtimeProjectRepository: ProjectRepository {

    /// Tiempo máximo para escribir o para recibir la primera lista: sin conexión, Firebase espera
    /// indefinidamente y no avisa.
    private let timeout: TimeInterval
    private let logger = Logger(subsystem: "com.devtandem.app", category: "ProjectRepository")

    /// Se obtiene en cada uso para no tocar Firebase antes de `FirebaseApp.configure()`.
    private var database: Database { Database.database() }

    init(timeout: TimeInterval = 15) {
        self.timeout = timeout
    }

    private var projectsReference: DatabaseReference {
        database.reference(withPath: ProjectQueries.path)
    }

    // MARK: - Crear

    func create(_ record: ProjectRecord) async throws(RemoteDataError) -> String {
        let reference = projectsReference.childByAutoId()
        guard let projectId = reference.key else {
            logger.error("childByAutoId no devolvió una clave")
            throw .unexpected(code: -1)
        }

        var payload: [String: Any]
        do {
            guard let encoded = try Database.Encoder().encode(record) as? [String: Any] else {
                logger.error("El proyecto no se codificó como diccionario")
                throw RemoteDataError.unexpected(code: -1)
            }
            payload = encoded
        } catch let error as RemoteDataError {
            throw error
        } catch {
            logger.error("No se pudo codificar el proyecto: \(String(describing: type(of: error)), privacy: .public)")
            throw .unexpected(code: -1)
        }
        // La fecha de creación la pone el servidor (las reglas exigen createdAt == now).
        payload[ProjectRecord.CodingKeys.createdAt.rawValue] = ServerValue.timestamp()

        let outcome = await perform { completion in
            reference.setValue(payload) { error, _ in completion(error) }
        }
        try handle(outcome, operation: "create")
        return projectId
    }

    // MARK: - Evaluar (mentor)

    func evaluate(projectId: String, mentorId: String, mentorName: String, techStack: [String]) async throws(RemoteDataError) {
        let reference = projectsReference.child(projectId)
        let values: [String: Any] = [
            ProjectRecord.CodingKeys.status.rawValue: ProjectStatus.evaluated.rawValue,
            ProjectRecord.CodingKeys.mentorId.rawValue: mentorId,
            ProjectRecord.CodingKeys.mentorName.rawValue: mentorName,
            // Mapa {techId: true}: reemplaza el nodo techStack completo.
            ProjectRecord.CodingKeys.techStack.rawValue: ProjectRecord.techStackValue(techStack)
        ]
        let outcome = await perform { completion in
            reference.updateChildValues(values) { error, _ in completion(error) }
        }
        try handle(outcome, operation: "evaluate")
    }

    // MARK: - Tomar (junior)

    func take(projectId: String, juniorId: String, juniorName: String) async throws(RemoteDataError) {
        let reference = projectsReference.child(projectId)
        let values: [String: Any] = [
            ProjectRecord.CodingKeys.status.rawValue: ProjectStatus.inProgress.rawValue,
            ProjectRecord.CodingKeys.juniorId.rawValue: juniorId,
            ProjectRecord.CodingKeys.juniorName.rawValue: juniorName,
            ProjectRecord.CodingKeys.takenAt.rawValue: ServerValue.timestamp()
        ]
        let outcome = await perform { completion in
            reference.updateChildValues(values) { error, _ in completion(error) }
        }
        try handle(outcome, operation: "take")
    }

    // MARK: - Escritura con tiempo máximo

    private enum WriteOutcome: Sendable {
        case saved
        case failed(Error)
        case timedOut
    }

    /// Ejecuta la escritura y espera lo que llegue primero: la respuesta del servidor o el timeout.
    private func perform(_ write: (@escaping (Error?) -> Void) -> Void) async -> WriteOutcome {
        let timeout = timeout
        return await withCheckedContinuation { (continuation: CheckedContinuation<WriteOutcome, Never>) in
            let gate = ResumeOnceGate(continuation)
            write { error in
                gate.resume(with: error.map { .failed($0) } ?? .saved)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                gate.resume(with: .timedOut)
            }
        }
    }

    private func handle(_ outcome: WriteOutcome, operation: String) throws(RemoteDataError) {
        switch outcome {
        case .saved:
            return
        case .failed(let error):
            let nsError = error as NSError
            logger.error("\(operation, privacy: .public) falló: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public)")
            throw RemoteDataError.fromDatabaseError(error)
        case .timedOut:
            // Sin esto, la escritura quedaría en cola y se aplicaría sola al volver la conexión,
            // aunque el usuario ya vio el error (y podría reintentar y duplicar el proyecto).
            database.purgeOutstandingWrites()
            logger.error("\(operation, privacy: .public) superó el tiempo máximo de \(self.timeout, privacy: .public) s")
            throw .timeout
        }
    }

    // MARK: - Listas en vivo

    func projects(matching query: ProjectQuery) -> AsyncStream<ProjectListEvent> {
        var databaseQuery = projectsReference
            .queryOrdered(byChild: query.orderByChild)
            .queryEqual(toValue: query.equalTo)
        if let limit = query.limitToFirst {
            databaseQuery = databaseQuery.queryLimited(toFirst: UInt(limit))
        }
        let observed = ObservedQuery(databaseQuery)
        let timeout = timeout
        let logger = logger

        return AsyncStream { continuation in
            let firstEvent = FirstEventFlag()
            let handle = observed.query.observe(.value, with: { snapshot in
                firstEvent.mark()
                // Se decodifica aquí: DataSnapshot no es Sendable y no debe salir del callback.
                continuation.yield(.loaded(Self.decodeProjects(snapshot, logger: logger)))
            }, withCancel: { error in
                // Firebase quita el listener al cancelarlo (por ejemplo, si las reglas niegan la lectura).
                firstEvent.mark()
                let nsError = error as NSError
                logger.error("Listener de proyectos cancelado: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public)")
                continuation.yield(.failed(RemoteDataError.fromDatabaseError(error)))
                continuation.finish()
            })
            observed.handle = handle

            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                if !firstEvent.isMarked {
                    logger.error("La lista de proyectos no llegó en \(timeout, privacy: .public) s")
                    continuation.yield(.failed(.timeout))
                }
            }

            continuation.onTermination = { _ in
                observed.stop()
            }
        }
    }

    /// Convierte el resultado de la consulta en proyectos, del más reciente al más antiguo.
    /// Un proyecto que no se puede decodificar se omite y se registra, sin tumbar la lista.
    private static func decodeProjects(_ snapshot: DataSnapshot, logger: Logger) -> [Project] {
        var projects: [Project] = []
        var skipped = 0
        for case let child as DataSnapshot in snapshot.children.allObjects {
            do {
                projects.append(Project(id: child.key, record: try child.data(as: ProjectRecord.self)))
            } catch {
                skipped += 1
            }
        }
        if skipped > 0 {
            // No se registra el contenido: tiene datos de los usuarios.
            logger.error("Se omitieron \(skipped, privacy: .public) proyectos que no se pudieron decodificar")
        }
        return projects.sorted { $0.createdAt > $1.createdAt }
    }
}

/// Guarda la consulta y el handle del listener para quitarlo al terminar el stream,
/// que puede ocurrir desde cualquier hilo.
private nonisolated final class ObservedQuery: @unchecked Sendable {
    let query: DatabaseQuery
    private let lock = NSLock()
    private var storedHandle: DatabaseHandle?

    init(_ query: DatabaseQuery) {
        self.query = query
    }

    var handle: DatabaseHandle? {
        get { lock.withLock { storedHandle } }
        set { lock.withLock { storedHandle = newValue } }
    }

    func stop() {
        let current: DatabaseHandle? = lock.withLock {
            let value = storedHandle
            storedHandle = nil
            return value
        }
        if let current {
            query.removeObserver(withHandle: current)
        }
    }
}

/// Marca, de forma segura entre hilos, que ya llegó el primer evento del listener.
private nonisolated final class FirstEventFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var marked = false

    func mark() {
        lock.withLock { marked = true }
    }

    var isMarked: Bool {
        lock.withLock { marked }
    }
}
