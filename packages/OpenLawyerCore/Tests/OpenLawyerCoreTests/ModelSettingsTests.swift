import XCTest
@testable import OpenLawyerCore

final class ModelSettingsTests: XCTestCase {
    func testModelSettingsHaveNoBundledEndpointDefaults() {
        let defaults = AppSettings.default
        XCTAssertEqual(defaults.baseURL, "")
        XCTAssertEqual(defaults.model, "")
        XCTAssertEqual(defaults.apiKey, "")
        XCTAssertFalse(defaults.isModelConfigured)
    }

    func testModelConfigurationRequiresAllOwnFields() {
        XCTAssertFalse(AppSettings(baseURL: "", model: "", apiKey: "").isModelConfigured)
        XCTAssertFalse(AppSettings(baseURL: "http://localhost:11434/v1", model: "own-model", apiKey: "").isModelConfigured)
        XCTAssertFalse(AppSettings(baseURL: "", model: "own-model", apiKey: "own-key").isModelConfigured)
        XCTAssertFalse(AppSettings(baseURL: "http://localhost:11434/v1", model: "", apiKey: "own-key").isModelConfigured)
        XCTAssertTrue(AppSettings(baseURL: "http://localhost:11434/v1", model: "own-model", apiKey: "own-key").isModelConfigured)
    }

    func testLLMClientRejectsMissingOwnEndpointAndModel() async {
        let client = LLMClient()

        do {
            _ = try await client.complete(
                settings: AppSettings(baseURL: "", model: "own-model", apiKey: "own-key"),
                system: "只回复 OK。",
                user: "ping"
            )
            XCTFail("expected missing base URL error")
        } catch let error as LLMError {
            XCTAssertEqual(error.errorDescription, "尚未填写模型接口地址")
        } catch {
            XCTFail("unexpected error: \(error)")
        }

        do {
            _ = try await client.complete(
                settings: AppSettings(baseURL: "http://127.0.0.1:9/v1", model: "", apiKey: "own-key"),
                system: "只回复 OK。",
                user: "ping"
            )
            XCTFail("expected missing model error")
        } catch let error as LLMError {
            XCTAssertEqual(error.errorDescription, "尚未填写模型名称")
        } catch {
            XCTFail("unexpected error: \(error)")
        }

        do {
            _ = try await client.complete(
                settings: AppSettings(baseURL: "http://127.0.0.1:9/v1", model: "own-model", apiKey: ""),
                system: "只回复 OK。",
                user: "ping"
            )
            XCTFail("expected missing API key error")
        } catch let error as LLMError {
            XCTAssertEqual(error.errorDescription, "尚未填写模型 API Key")
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }
}
