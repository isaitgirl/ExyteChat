//
//  OperationsSplitTests.swift
//
//  isaCloud: row and section indexes of the operations split (UIList+OperationsSplit.swift).
//  Inserts are applied against the final sections and deletes against the initial sections,
//  so each index must point to a row that really changed in the section it names.
//

import SwiftUI
import Testing
import Foundation
@testable import ExyteChat

struct OperationsSplitTests {

    typealias Split = UIList<EmptyView>.SplitInfo

    private let user = User(id: "ana", name: "Ana", isCurrentUser: true)
    private let dayA = Date(timeIntervalSince1970: 0) // older day
    private let dayB = Date(timeIntervalSince1970: 86_400 * 2) // newer day

    private func row(_ id: String, date: Date) -> MessageRow {
        let message = Message(id: id, user: user, createdAt: date, attributedText: AttributedString(id))
        return MessageRow(message: message, positionInUserGroup: .single, positionInMessagesSection: .single, commentsPosition: nil)
    }

    private func section(_ date: Date, _ ids: [String]) -> MessagesSection {
        MessagesSection(date: date, rows: ids.map { row($0, date: date) })
    }

    // Every insert must name a row that is new in its final section,
    // every delete must name a row that is gone from its initial section.
    private func violations(oldSections: [MessagesSection], newSections: [MessagesSection], split: Split) -> [String] {
        var result = [String]()

        for operation in split.insertOperations {
            guard case let .insert(s, r) = operation else { continue }
            guard s < newSections.count, r < newSections[s].rows.count else {
                result.append("insert(\(s), \(r)) is out of bounds in the final sections")
                continue
            }
            let date = newSections[s].date
            let id = newSections[s].rows[r].id
            let oldIDs = oldSections.filter { $0.date == date }.flatMap { $0.rows.map { $0.id } }
            if oldIDs.contains(id) {
                result.append("insert(\(s), \(r)) points to \(id), which already existed in that day")
            }
        }

        for operation in split.deleteOperations {
            guard case let .delete(s, r) = operation else { continue }
            guard s < oldSections.count, r < oldSections[s].rows.count else {
                result.append("delete(\(s), \(r)) is out of bounds in the initial sections")
                continue
            }
            let date = oldSections[s].date
            let id = oldSections[s].rows[r].id
            let newIDs = newSections.filter { $0.date == date }.flatMap { $0.rows.map { $0.id } }
            if newIDs.contains(id) {
                result.append("delete(\(s), \(r)) points to \(id), which still exists in that day")
            }
        }

        return result
    }

    @Test func newTopSectionWithRowsInsertedBelowGoesToTheRightSection() {
        let old = [section(dayA, ["a1", "a2", "a3", "a4", "a5"])]
        let newRows = ["a1", "a2", "a3", "a4", "a5"] + (1...50).map { "n\($0)" }
        let new = [section(dayB, ["b1", "b2", "b3"]), section(dayA, newRows)]

        let split = Split.operationsSplit(oldSections: old, newSections: new)

        #expect(violations(oldSections: old, newSections: new, split: split).isEmpty)
        #expect(split.insertOperations.contains { operation in
            if case .insertSection(0) = operation { return true }
            return false
        })
        let rowSections = split.insertOperations.compactMap { operation -> Int? in
            if case let .insert(s, _) = operation { return s }
            return nil
        }
        #expect(rowSections.count == 50)
        #expect(rowSections.allSatisfy { $0 == 1 })
    }

    @Test func removedTopSectionWithRowsDeletedBelowGoesToTheRightSection() {
        let old = [section(dayB, ["b1", "b2"]), section(dayA, ["a1", "a2", "a3", "a4", "a5", "a6"])]
        let new = [section(dayA, ["a1", "a2", "a3", "a4"])]

        let split = Split.operationsSplit(oldSections: old, newSections: new)

        #expect(violations(oldSections: old, newSections: new, split: split).isEmpty)
        #expect(split.deleteOperations.contains { operation in
            if case .deleteSection(0) = operation { return true }
            return false
        })
        let rowSections = split.deleteOperations.compactMap { operation -> Int? in
            if case let .delete(s, _) = operation { return s }
            return nil
        }
        #expect(rowSections.count == 2)
        #expect(rowSections.allSatisfy { $0 == 1 })
    }

    @Test func rowChangesInASingleSectionStillWork() {
        let old = [section(dayA, ["a1", "a2", "a3", "a4"])]
        let new = [section(dayA, ["a1", "x1", "a3", "a4", "a5"])]

        let split = Split.operationsSplit(oldSections: old, newSections: new)

        #expect(violations(oldSections: old, newSections: new, split: split).isEmpty)
        #expect(split.deleteOperations.count == 1)
        #expect(split.insertOperations.count == 2)
        #expect(split.insertOperations.allSatisfy { operation in
            if case let .insert(s, _) = operation { return s == 0 }
            return false
        })
    }
}
