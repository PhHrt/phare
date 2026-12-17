import Testing

@testable import PhareCore

@Suite("Rangée Système de l'Aperçu")
struct SystemGroupingTests {
    @Test func fourCardsBecomeOneRow() {
        #expect(
            SystemGrouping.items([.cpu, .memory, .battery, .network]) == [.system([.cpu, .memory, .battery, .network])])
    }

    @Test func rowTakesPlaceOfFirstAndKeepsChosenOrder() {
        let items = SystemGrouping.items([.today, .network, .agents, .cpu, .quota, .battery])
        #expect(items == [.card(.today), .system([.network, .cpu, .battery]), .card(.agents), .card(.quota)])
    }

    @Test func twoCardsAreEnough() {
        #expect(SystemGrouping.items([.memory, .today, .battery]) == [.system([.memory, .battery]), .card(.today)])
    }

    @Test func singleCardStaysAlone() {
        #expect(SystemGrouping.items([.today, .battery, .agents]) == [.card(.today), .card(.battery), .card(.agents)])
    }

    @Test func noSystemCardChangesNothing() {
        #expect(SystemGrouping.items([.today, .quota]) == [.card(.today), .card(.quota)])
        #expect(SystemGrouping.items([]).isEmpty)
    }

    @Test func editingKeepsEveryCardSeparate() {
        let all: [DrawerCardKind] = [.cpu, .memory, .battery, .network, .today]
        #expect(SystemGrouping.items(all, editing: true) == all.map(SystemGrouping.Item.card))
    }
}
