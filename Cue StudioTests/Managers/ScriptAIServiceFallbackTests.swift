//
//  ScriptAIServiceFallbackTests.swift
//  Cue StudioTests
//

import Foundation
import FoundationModels
import Testing
@testable import Cue_Studio

/// `ScriptAIService` falling back and retrying.
@Suite("ScriptAIService fallback")
@MainActor
struct ScriptAIServiceFallbackTests {
    private let ranOut = LanguageModelError.contextSizeExceeded(.init(contextSize: 4096, tokenCount: 4100, debugDescription: "ran out"))

    private func service() -> ScriptAIService {
        ScriptAIService(usesPrivateCloudCompute: false, capabilities: FakeAIModelCapabilities())
    }

    private func plan(usable: Set<AIModelRoute> = [.onDevice]) -> AIPlan {
        AIPlan(route: .onDevice, usable: usable)
    }

    @Test func aShortRequestThatRanOutIsTriedOnceMore() async throws {
        var calls = 0
        let result = try await service().withFallback(plan(), retriesRunaway: true) { _ in
            calls += 1
            if calls == 1 { throw ranOut }
            return "ok"
        }
        #expect(result == "ok" && calls == 2)
    }

    @Test func aLongRequestIsNotRetriedAndSaysTooLong() async {
        var calls = 0
        do {
            _ = try await service().withFallback(plan(), retriesRunaway: false) { _ -> String in
                calls += 1
                throw ranOut
            }
            Issue.record("Should have failed")
        } catch let error as ScriptAIError {
            guard case .tooLong = error else { Issue.record("Expected too long, got \(error)"); return }
            #expect(calls == 1)
        } catch {
            Issue.record("Unexpected \(error)")
        }
    }

    @Test func aRequestThatKeepsRunningOutGivesUpAfterOneRetry() async {
        var calls = 0
        do {
            _ = try await service().withFallback(plan(), retriesRunaway: true) { _ -> String in
                calls += 1
                throw ranOut
            }
        } catch let error as ScriptAIError {
            guard case .tooLong = error else { Issue.record("Expected too long, got \(error)"); return }
            #expect(calls == 2)
        } catch {
            Issue.record("Unexpected \(error)")
        }
    }

    @Test func aCancellationIsPassedOnAsIsAndNeverRetried() async {
        var calls = 0
        do {
            _ = try await service().withFallback(plan(usable: [.onDevice, .privateCloud]), retriesRunaway: true) { _ -> String in
                calls += 1
                throw CancellationError()
            }
        } catch {
            #expect(error is CancellationError)
        }
        #expect(calls == 1)
    }

    /// A model the plan doesn't list is never tried, however the failure reads.
    @Test func aModelOutsideThePlanIsNeverTheFallback() async {
        var models: [AIModelRoute] = []
        do {
            _ = try await service().withFallback(plan(usable: [.onDevice])) { model -> String in
                models.append(model)
                throw LanguageModelError.unsupportedLanguageOrLocale(.init(languageCode: "th", debugDescription: "th"))
            }
        } catch let error as ScriptAIError {
            guard case .unsupportedLanguage = error else { Issue.record("Expected the language error, got \(error)"); return }
        } catch {
            Issue.record("Unexpected \(error)")
        }
        #expect(models == [.onDevice])
    }

    @Test func aRateLimitIsNotRetriedAndIsToldAsARest() async {
        var calls = 0
        do {
            _ = try await service().withFallback(plan(usable: [.onDevice, .privateCloud]), retriesRunaway: true) { _ -> String in
                calls += 1
                throw LanguageModelError.rateLimited(.init(resetDate: nil, debugDescription: "limited"))
            }
        } catch let error as ScriptAIError {
            guard case .rateLimited = error else { Issue.record("Expected a rest, got \(error)"); return }
            #expect(calls == 1)
        } catch {
            Issue.record("Unexpected \(error)")
        }
    }

    @Test func aPreparingModelIsToldAsSuch() async {
        do {
            _ = try await service().withFallback(plan()) { _ -> String in
                throw SystemLanguageModel.Error.assetsUnavailable(.init(debugDescription: "downloading"))
            }
        } catch let error as ScriptAIError {
            guard case .modelPreparing = error else { Issue.record("Expected preparing, got \(error)"); return }
        } catch {
            Issue.record("Unexpected \(error)")
        }
    }
}
