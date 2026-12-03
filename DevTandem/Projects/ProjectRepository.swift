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

/// Evento de un dato en vivo (una lista de proyectos, las propuestas de un proyecto, …).
nonisolated enum LiveEvent<Value: Equatable & Sendable>: Equatable, Sendable {
    /// Valor completo y actual.
    case loaded(Value)
    /// No se pudo cargar. Con `.timeout` el listener sigue activo y puede llegar `.loaded` después.
    case failed(RemoteDataError)
}

/// Contenido del nodo de un proyecto escuchado en vivo.
nonisolated enum ProjectNode: Equatable, Sendable {
    case found(Project)
    /// El nodo no existe.
    case missing
    /// Existe, pero no tiene la forma del contrato de datos (por ejemplo, se editó a mano en la consola).
    case invalid
}

/// Lista de proyectos en vivo, la más reciente primero.
typealias ProjectListEvent = LiveEvent<[Project]>

/// Rutas de las propuestas: `/proposals/{projectId}/{mentorId}`.
nonisolated enum ProposalPaths {
    static let root = "proposals"
}

/// Rutas de las postulaciones: `/applications/{projectId}/{juniorId}`.
nonisolated enum ApplicationPaths {
    static let root = "applications"
}

/// Lectura y escritura de proyectos en `/projects` y de sus propuestas en `/proposals`.
protocol ProjectRepository: AnyObject {
    /// Crea el proyecto y devuelve su id. `createdAt` lo pone el servidor.
    func create(_ record: ProjectRecord) async throws(RemoteDataError) -> String
    /// Lista en vivo de los proyectos de la consulta. El listener se quita al terminar el stream.
    func projects(matching query: ProjectQuery) -> AsyncStream<ProjectListEvent>
    /// Un proyecto en vivo (`/projects/{id}`).
    /// Si las reglas dejan de permitir la lectura (por ejemplo, el cliente aceptó la propuesta de otro senior),
    /// Firebase cancela el listener y llega `.failed(.permissionDenied)`.
    func project(id: String) -> AsyncStream<LiveEvent<ProjectNode>>

    // MARK: Propuestas

    /// Propuestas de un proyecto en vivo, de la más barata a la más cara. Solo el cliente dueño puede leerlas.
    func proposals(forProject projectId: String) -> AsyncStream<LiveEvent<[Proposal]>>
    /// Propuesta de un senior en vivo (nil si no envió ninguna o la retiró).
    func proposal(forProject projectId: String, mentorId: String) -> AsyncStream<LiveEvent<Proposal?>>
    /// Envía o reemplaza la propuesta del senior. `updatedAt` lo pone el servidor; `createdAt` también
    /// si `isNew`, y si no, se conserva el del registro (las reglas no dejan cambiarlo).
    func submitProposal(_ record: ProposalRecord, projectId: String, mentorId: String, isNew: Bool) async throws(RemoteDataError)
    /// Retira (borra) la propuesta. Las reglas lo rechazan si el proyecto ya no está abierto.
    func withdrawProposal(projectId: String, mentorId: String) async throws(RemoteDataError)
    /// El cliente acepta la propuesta: el proyecto pasa a `evaluated` con el senior, el stack, el precio
    /// y los hitos de la propuesta. Las reglas comparan cada dato con la propuesta guardada.
    func acceptProposal(_ proposal: Proposal) async throws(RemoteDataError)

    // MARK: Postulaciones

    /// Postulaciones de un proyecto en vivo. Solo el senior asignado puede leerlas.
    func applications(forProject projectId: String) -> AsyncStream<LiveEvent<[Application]>>
    /// Postulación de un junior en vivo (nil si no postuló o se retiró).
    func application(forProject projectId: String, juniorId: String) -> AsyncStream<LiveEvent<Application?>>
    /// El junior postula. `createdAt` lo pone el servidor. Las reglas exigen que el snapshot coincida con su perfil.
    func apply(_ record: ApplicationRecord, projectId: String, juniorId: String) async throws(RemoteDataError)
    /// El junior retira (borra) su postulación. Las reglas lo rechazan si el senior ya eligió.
    func withdrawApplication(projectId: String, juniorId: String) async throws(RemoteDataError)
    /// El senior asignado elige al junior: el proyecto pasa a `inProgress` con juniorId, juniorName y takenAt.
    func selectJunior(_ application: Application) async throws(RemoteDataError)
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

        var payload = try encodedDictionary(record, what: "el proyecto")
        // La fecha de creación la pone el servidor (las reglas exigen createdAt == now).
        payload[ProjectRecord.CodingKeys.createdAt.rawValue] = ServerValue.timestamp()

        let outcome = await perform { completion in
            reference.setValue(payload) { error, _ in completion(error) }
        }
        try handle(outcome, operation: "create")
        return projectId
    }

    // MARK: - Propuestas

    private func proposalReference(projectId: String, mentorId: String) -> DatabaseReference {
        database.reference(withPath: ProposalPaths.root).child(projectId).child(mentorId)
    }

    func submitProposal(_ record: ProposalRecord, projectId: String, mentorId: String, isNew: Bool) async throws(RemoteDataError) {
        var payload = try encodedDictionary(record, what: "la propuesta")
        // Las reglas exigen updatedAt == now, y createdAt == now solo al crearla (después no cambia).
        payload[ProposalRecord.CodingKeys.updatedAt.rawValue] = ServerValue.timestamp()
        if isNew {
            payload[ProposalRecord.CodingKeys.createdAt.rawValue] = ServerValue.timestamp()
        }
        let reference = proposalReference(projectId: projectId, mentorId: mentorId)
        // setValue reemplaza el nodo completo: un hito quitado al editar desaparece.
        let outcome = await perform { completion in
            reference.setValue(payload) { error, _ in completion(error) }
        }
        try handle(outcome, operation: isNew ? "submitProposal" : "editProposal")
    }

    func withdrawProposal(projectId: String, mentorId: String) async throws(RemoteDataError) {
        let reference = proposalReference(projectId: projectId, mentorId: mentorId)
        let outcome = await perform { completion in
            reference.removeValue { error, _ in completion(error) }
        }
        try handle(outcome, operation: "withdrawProposal")
    }

    func acceptProposal(_ proposal: Proposal) async throws(RemoteDataError) {
        var milestones: [String: Any] = [:]
        for (index, plan) in proposal.milestones.enumerated() {
            milestones[ContractKey.milestone(index).stringValue] = try encodedDictionary(
                Milestone(plan: plan, escrowStatus: .funded),
                what: "un hito"
            )
        }
        typealias Keys = ProjectRecord.CodingKeys
        // updateChildValues reemplaza techStack y milestones completos y deja intactos los demás campos.
        let values: [String: Any] = [
            Keys.status.rawValue: ProjectStatus.evaluated.rawValue,
            Keys.mentorId.rawValue: proposal.mentorId,
            Keys.mentorName.rawValue: proposal.mentorName,
            Keys.techStack.rawValue: ContractCoding.technologyMap(proposal.techStack),
            Keys.price.rawValue: proposal.price,
            Keys.milestones.rawValue: milestones
        ]
        let reference = projectsReference.child(proposal.projectId)
        let outcome = await perform { completion in
            reference.updateChildValues(values) { error, _ in completion(error) }
        }
        try handle(outcome, operation: "acceptProposal")
    }

    func proposals(forProject projectId: String) -> AsyncStream<LiveEvent<[Proposal]>> {
        let reference = database.reference(withPath: ProposalPaths.root).child(projectId)
        return observe(reference, what: "propuestas") { snapshot, logger in
            Self.decodeProposals(snapshot, projectId: projectId, logger: logger)
        }
    }

    func proposal(forProject projectId: String, mentorId: String) -> AsyncStream<LiveEvent<Proposal?>> {
        let reference = proposalReference(projectId: projectId, mentorId: mentorId)
        return observe(reference, what: "propuesta propia") { snapshot, logger in
            guard snapshot.exists() else { return nil }
            do {
                return Proposal(projectId: projectId, mentorId: mentorId, record: try snapshot.data(as: ProposalRecord.self))
            } catch {
                logger.error("La propuesta propia no se pudo decodificar")
                return nil
            }
        }
    }

    /// Propuestas de la más barata a la más cara (a igual precio, la de menos días).
    /// Una propuesta que no se puede decodificar se omite y se registra, sin tumbar la lista.
    nonisolated private static func decodeProposals(_ snapshot: DataSnapshot, projectId: String, logger: Logger) -> [Proposal] {
        var proposals: [Proposal] = []
        var skipped = 0
        for case let child as DataSnapshot in snapshot.children.allObjects {
            do {
                proposals.append(Proposal(projectId: projectId, mentorId: child.key, record: try child.data(as: ProposalRecord.self)))
            } catch {
                skipped += 1
            }
        }
        if skipped > 0 {
            logger.error("Se omitieron \(skipped, privacy: .public) propuestas que no se pudieron decodificar")
        }
        return proposals.sorted { ($0.price, $0.totalDays) < ($1.price, $1.totalDays) }
    }

    /// Codifica un valor como diccionario para escribirlo en Realtime Database.
    private func encodedDictionary<Value: Encodable>(_ value: Value, what: String) throws(RemoteDataError) -> [String: Any] {
        do {
            guard let encoded = try Database.Encoder().encode(value) as? [String: Any] else {
                logger.error("\(what, privacy: .public) no se codificó como diccionario")
                throw RemoteDataError.unexpected(code: -1)
            }
            return encoded
        } catch let error as RemoteDataError {
            throw error
        } catch {
            logger.error("No se pudo codificar \(what, privacy: .public): \(String(describing: type(of: error)), privacy: .public)")
            throw .unexpected(code: -1)
        }
    }

    // MARK: - Postulaciones

    private func applicationReference(projectId: String, juniorId: String) -> DatabaseReference {
        database.reference(withPath: ApplicationPaths.root).child(projectId).child(juniorId)
    }

    func apply(_ record: ApplicationRecord, projectId: String, juniorId: String) async throws(RemoteDataError) {
        var payload = try encodedDictionary(record, what: "la postulación")
        // La fecha la pone el servidor (las reglas exigen createdAt == now).
        payload[ApplicationRecord.CodingKeys.createdAt.rawValue] = ServerValue.timestamp()
        let reference = applicationReference(projectId: projectId, juniorId: juniorId)
        let outcome = await perform { completion in
            reference.setValue(payload) { error, _ in completion(error) }
        }
        try handle(outcome, operation: "apply")
    }

    func withdrawApplication(projectId: String, juniorId: String) async throws(RemoteDataError) {
        let reference = applicationReference(projectId: projectId, juniorId: juniorId)
        let outcome = await perform { completion in
            reference.removeValue { error, _ in completion(error) }
        }
        try handle(outcome, operation: "withdrawApplication")
    }

    func selectJunior(_ application: Application) async throws(RemoteDataError) {
        typealias Keys = ProjectRecord.CodingKeys
        let values: [String: Any] = [
            Keys.status.rawValue: ProjectStatus.inProgress.rawValue,
            Keys.juniorId.rawValue: application.juniorId,
            Keys.juniorName.rawValue: application.juniorName,
            Keys.takenAt.rawValue: ServerValue.timestamp()
        ]
        let reference = projectsReference.child(application.projectId)
        let outcome = await perform { completion in
            reference.updateChildValues(values) { error, _ in completion(error) }
        }
        try handle(outcome, operation: "selectJunior")
    }

    func applications(forProject projectId: String) -> AsyncStream<LiveEvent<[Application]>> {
        let reference = database.reference(withPath: ApplicationPaths.root).child(projectId)
        return observe(reference, what: "postulaciones") { snapshot, logger in
            var applications: [Application] = []
            var skipped = 0
            for case let child as DataSnapshot in snapshot.children.allObjects {
                do {
                    applications.append(Application(projectId: projectId, juniorId: child.key, record: try child.data(as: ApplicationRecord.self)))
                } catch {
                    skipped += 1
                }
            }
            if skipped > 0 {
                logger.error("Se omitieron \(skipped, privacy: .public) postulaciones que no se pudieron decodificar")
            }
            return applications.sorted { $0.createdAt < $1.createdAt }
        }
    }

    func application(forProject projectId: String, juniorId: String) -> AsyncStream<LiveEvent<Application?>> {
        let reference = applicationReference(projectId: projectId, juniorId: juniorId)
        return observe(reference, what: "postulación propia") { snapshot, logger in
            guard snapshot.exists() else { return nil }
            do {
                return Application(projectId: projectId, juniorId: juniorId, record: try snapshot.data(as: ApplicationRecord.self))
            } catch {
                logger.error("La postulación propia no se pudo decodificar")
                return nil
            }
        }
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

    // MARK: - Datos en vivo

    func projects(matching query: ProjectQuery) -> AsyncStream<ProjectListEvent> {
        var databaseQuery = projectsReference
            .queryOrdered(byChild: query.orderByChild)
            .queryEqual(toValue: query.equalTo)
        if let limit = query.limitToFirst {
            databaseQuery = databaseQuery.queryLimited(toFirst: UInt(limit))
        }
        return observe(databaseQuery, what: "proyectos") { snapshot, logger in
            Self.decodeProjects(snapshot, logger: logger)
        }
    }

    func project(id: String) -> AsyncStream<LiveEvent<ProjectNode>> {
        observe(projectsReference.child(id), what: "proyecto") { snapshot, logger in
            guard snapshot.exists() else { return .missing }
            do {
                return .found(Project(id: id, record: try snapshot.data(as: ProjectRecord.self)))
            } catch {
                logger.error("El proyecto no se pudo decodificar")
                return .invalid
            }
        }
    }

    /// Escucha la consulta y emite su valor decodificado cada vez que cambia.
    /// Si la primera respuesta no llega a tiempo emite `.timeout`, pero el listener sigue activo.
    /// El listener se quita al terminar el stream.
    private func observe<Value>(
        _ query: DatabaseQuery,
        what: String,
        decode: @escaping @Sendable (DataSnapshot, Logger) -> Value
    ) -> AsyncStream<LiveEvent<Value>> {
        let observed = ObservedQuery(query)
        let timeout = timeout
        let logger = logger

        return AsyncStream { continuation in
            let firstEvent = FirstEventFlag()
            let handle = observed.query.observe(.value, with: { snapshot in
                firstEvent.mark()
                // Se decodifica aquí: DataSnapshot no es Sendable y no debe salir del callback.
                continuation.yield(.loaded(decode(snapshot, logger)))
            }, withCancel: { error in
                // Firebase quita el listener al cancelarlo (por ejemplo, si las reglas niegan la lectura).
                firstEvent.mark()
                let nsError = error as NSError
                logger.error("Listener de \(what, privacy: .public) cancelado: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public)")
                continuation.yield(.failed(RemoteDataError.fromDatabaseError(error)))
                continuation.finish()
            })
            observed.handle = handle

            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                if !firstEvent.isMarked {
                    logger.error("Los datos de \(what, privacy: .public) no llegaron en \(timeout, privacy: .public) s")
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
    nonisolated private static func decodeProjects(_ snapshot: DataSnapshot, logger: Logger) -> [Project] {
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
