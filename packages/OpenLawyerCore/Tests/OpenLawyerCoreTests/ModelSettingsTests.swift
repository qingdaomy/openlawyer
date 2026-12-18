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

    func testExtractReplyFromContent() throws {
        let json = #"{"choices":[{"message":{"role":"assistant","content":"你好"}}]}"#
        XCTAssertEqual(try LLMClient.extractReply(from: Data(json.utf8)), "你好")
    }

    func testExtractReplyFallsBackToReasoningContentWhenContentEmpty() throws {
        let json = #"{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"","reasoning_content":"完整答复内容"}}]}"#
        XCTAssertEqual(try LLMClient.extractReply(from: Data(json.utf8)), "完整答复内容")
    }

    func testExtractReplyHandlesContentBlocksAndNullContent() throws {
        let blocks = #"{"choices":[{"message":{"content":[{"type":"text","text":"第一段"},{"type":"text","text":"第二段"}]}}]}"#
        XCTAssertEqual(try LLMClient.extractReply(from: Data(blocks.utf8)), "第一段\n第二段")
        let nullContent = #"{"choices":[{"message":{"content":null,"reasoning":"备用答复"}}]}"#
        XCTAssertEqual(try LLMClient.extractReply(from: Data(nullContent.utf8)), "备用答复")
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
