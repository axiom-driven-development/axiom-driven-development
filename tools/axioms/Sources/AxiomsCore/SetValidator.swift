/// The problems that show only when the axioms of a set are looked at together.
func setProblems(in axioms: [Axiom]) -> [Finding] {
    duplicateProblems(in: axioms) + replacementProblems(in: axioms) + derivationProblems(in: axioms)
        + axioms.flatMap(missingExamples)
}

func parentNotices(for axioms: [Axiom]) -> [Finding] {
    axioms.filter { $0.kind == .rule && !$0.status.isRepealed && $0.derivesFrom.isEmpty }.map {
        Finding($0.file, .noParent, "\($0.id.text) derives from no axiom yet", level: .notice)
    }
}

private func duplicateProblems(in axioms: [Axiom]) -> [Finding] {
    Dictionary(grouping: axioms, by: \.id).filter { $0.value.count > 1 }.sorted { $0.key < $1.key }.map { id, same in
        Finding(same[0].file, .duplicateID, "\(id.text) is also the id in \(same.dropFirst().map(\.file).joined(separator: ", "))")
    }
}

private func replacementProblems(in axioms: [Axiom]) -> [Finding] {
    let known = Set(axioms.map(\.id))
    return axioms.flatMap { axiom -> [Finding] in
        guard case .repealed(let ids) = axiom.status else { return [] }
        return ids.filter { !known.contains($0) }.map {
            Finding(axiom.file, .field, "`replaced_by` names \($0.text), which is not in the set")
        }
    }
}

private func missingExamples(of axiom: Axiom) -> [Finding] {
    guard axiom.kind == .rule, !axiom.status.isRepealed else { return [] }
    return Example.Class.allCases.filter { wanted in !axiom.examples.contains { $0.exampleClass == wanted } }.map {
        Finding(axiom.file, .noExample, "the rule \(axiom.id.text) has no \($0.rawValue) example")
    }
}

func derivationProblems(in axioms: [Axiom]) -> [Finding] {
    let byID = Dictionary(axioms.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var problems: [Finding] = []
    for axiom in axioms {
        for parentID in axiom.derivesFrom {
            guard let parent = byID[parentID] else {
                problems.append(
                    Finding(axiom.file, .unknownParent, "\(axiom.id.text) derives from \(parentID.text), which is not in the set"))
                continue
            }
            if axiom.kind == .principle, parent.kind == .rule {
                problems.append(
                    Finding(axiom.file, .parentKind, "the principle \(axiom.id.text) derives from the rule \(parentID.text)"))
            }
            if !axiom.status.isRepealed, parent.status.isRepealed {
                problems.append(
                    Finding(axiom.file, .repealedParent, "\(axiom.id.text) derives from \(parentID.text), which is repealed"))
            }
        }
    }
    return problems
        + cycles(in: byID).map { ids in
            Finding(
                byID[ids[0]]?.file ?? "", .cycle,
                ids.count == 1
                    ? "\(ids[0].text) derives from itself"
                    : "these derive from each other: \(ids.map(\.text).joined(separator: ", "))")
        }
}

/// The groups of axioms that derive from each other (Tarjan's strongly connected components), each in id order.
/// It keeps its own stack, because a chain of derivations can be longer than the call stack is deep.
private func cycles(in axioms: [AxiomID: Axiom]) -> [[AxiomID]] {
    var order: [AxiomID: Int] = [:]
    var lowest: [AxiomID: Int] = [:]
    var open: [AxiomID] = []
    var isOpen: Set<AxiomID> = []
    var found: [[AxiomID]] = []

    for start in axioms.keys.sorted() where order[start] == nil {
        var path: [(id: AxiomID, parents: ArraySlice<AxiomID>)] = []
        func enter(_ id: AxiomID) {
            order[id] = order.count
            lowest[id] = order[id]
            open.append(id)
            isOpen.insert(id)
            path.append((id, (axioms[id]?.derivesFrom ?? []).filter { axioms[$0] != nil }[...]))
        }
        enter(start)
        while let id = path.last?.id {
            if let parent = path[path.count - 1].parents.popFirst() {
                if order[parent] == nil {
                    enter(parent)
                } else if isOpen.contains(parent) {
                    lowest[id] = min(lowest[id] ?? 0, order[parent] ?? 0)
                }
                continue
            }
            path.removeLast()
            if let child = path.last?.id { lowest[child] = min(lowest[child] ?? 0, lowest[id] ?? 0) }
            guard lowest[id] == order[id], let position = open.lastIndex(of: id) else { continue }
            let group = Array(open[position...])
            open.removeSubrange(position...)
            isOpen.subtract(group)
            if group.count > 1 || axioms[id]?.derivesFrom.contains(id) == true { found.append(group.sorted()) }
        }
    }
    return found.sorted { $0[0] < $1[0] }
}
