import Foundation
import KelpieCore
import Testing

struct WorkerSteeringTests {
    private let since = Date(timeIntervalSince1970: 1000)
    private let now = Date(timeIntervalSince1970: 2000)
    private let terminal = TerminalID(rawValue: 7)

    private func agent(_ state: AgentState) -> AgentStatus {
        AgentStatus(kind: AgentKind(rawValue: "claude"), state: state, since: since, processID: 10, agentSession: "one", detail: AgentDetail(prompt: "go"))
    }

    private func failure(_ body: () throws(CommandError) -> some Any) -> String? {
        do {
            _ = try body()
            return nil
        } catch let .invalidArguments(reason) {
            return reason
        } catch {
            return String(describing: error)
        }
    }

    @Test func textGoesOnlyToAnIdleOrDoneAgent() throws {
        #expect(try AgentSteer.send("next", to: agent(.idle), of: terminal) == AgentSteer(agentSession: "one", since: since, action: .send("next")))
        #expect(try AgentSteer.send("next", to: agent(.done), of: terminal).action == .send("next"))
        #expect(failure { () throws(CommandError) in try AgentSteer.send("next", to: agent(.running), of: terminal) }
            == "the worker in terminal 7 is running, so interrupt it first or wait until it is done")
        #expect(failure { () throws(CommandError) in try AgentSteer.send("next", to: agent(.waiting), of: terminal) }?.contains("is waiting") == true)
        #expect(failure { () throws(CommandError) in try AgentSteer.send("next", to: nil, of: terminal) } == "the worker in terminal 7 has no agent")
        #expect(failure { () throws(CommandError) in try AgentSteer.send(" \n", to: agent(.idle), of: terminal) } == "text is required")
    }

    @Test func onlyARunningOrWaitingAgentHasATurnToInterrupt() {
        #expect(AgentSteer.interrupt(agent(.running))?.action == .interrupt)
        #expect(AgentSteer.interrupt(agent(.waiting))?.action == .interrupt)
        #expect(AgentSteer.interrupt(agent(.idle)) == nil)
        #expect(AgentSteer.interrupt(agent(.done)) == nil)
        #expect(AgentSteer.interrupt(nil) == nil)
    }

    @Test func theHostTakesASteerOnlyForTheStateTheAppSaw() {
        let sent = agent(.done).after(AgentSteer(agentSession: "one", since: since, action: .send("x")), now: now)
        #expect(sent?.state == .running)
        #expect(sent?.since == now)
        #expect(agent(.idle).after(AgentSteer(agentSession: "one", since: since.addingTimeInterval(-1), action: .send("x")), now: now) == nil)
        #expect(agent(.running).after(AgentSteer(agentSession: "one", since: since, action: .send("x")), now: now) == nil)
        #expect(agent(.idle).after(AgentSteer(agentSession: "two", since: since, action: .send("x")), now: now) == nil)

        let interrupted = agent(.waiting).after(AgentSteer(agentSession: "one", since: since.addingTimeInterval(-9), action: .interrupt), now: now)
        #expect(interrupted?.state == .idle)
        #expect(agent(.done).after(AgentSteer(agentSession: "one", since: since, action: .interrupt), now: now) == nil)

        #expect(agent(.running).after(AgentSteer(agentSession: "one", since: .distantPast, action: .stop), now: now) == agent(.running))
        #expect(agent(.running).after(AgentSteer(agentSession: "two", since: since, action: .stop), now: now) == nil)
    }

    @Test func onlyTheOrchestratorsOwnWorkersCanBeSteered() throws {
        let owned = try #require(SessionID(rawValue: "aaaaaaaaaaaa"))
        let other = try #require(SessionID(rawValue: "bbbbbbbbbbbb"))
        let worker = OwnedWorker(session: owned, project: "/p", worktree: "/w", branch: "b", started: since)
        let roster = WorkerRoster([worker])

        #expect(try roster.worker(holding: owned, terminal: terminal) == worker)
        #expect(failure { () throws(CommandError) in try roster.worker(holding: other, terminal: terminal) }
            == "terminal 7 is not a worker of the orchestrator, see kelpie worker list")
        #expect(failure { () throws(CommandError) in try roster.worker(holding: nil, terminal: terminal) }?.contains("not a worker") == true)
    }

    @Test func aWorkerIsNamedByItsTerminal() throws {
        #expect(try WorkerTarget(arguments: ["terminal": "7"]).terminal == terminal)
        #expect(try WorkerTarget(arguments: ["terminal": "7", "text": "hi"], allowing: "text").terminal == terminal)
        #expect(failure { () throws(CommandError) in try WorkerTarget(arguments: [:]) } == "terminal must be a worker's terminal ID from kelpie worker list")
        #expect(failure { () throws(CommandError) in try WorkerTarget(arguments: ["terminal": "7", "text": "hi"]) } == "unknown argument text")
    }
}
