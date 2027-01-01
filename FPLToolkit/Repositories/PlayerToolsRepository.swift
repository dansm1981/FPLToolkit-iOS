import Foundation

/// What player insights is showing: the period, filters, columns, sort and chart. The server checks
/// and applies all of it.
struct ExplorerQuery: Hashable, Sendable {
    /// The whole season, each player's last N, or a range of gameweeks.
    enum Period: Hashable, Sendable {
        case season
        case lastGameweeks(Int)
        /// Each club's last N matches: blanks skipped, doubles counted.
        case lastMatches(Int)
        case range(Int, Int)
    }

    var period = Period.season
    var position: Position?
    var club: Int?
    var search = ""
    var minPrice: Double?
    var maxPrice: Double?
    var maxOwnership: Double?
    var minMinutes = 0
    var availableOnly = false
    /// Only these players (your squad or shortlist); nil for everyone.
    var ids: [Int]?
    /// Empty: the server's own choice of columns.
    var columns: [String] = []
    var sort = "total_points"
    /// Nil: the column's own order (highest first, except fixture difficulty).
    var ascending: Bool?
    var per90 = false
    var fdrHorizon = 6
    var chart: String?

    var items: [URLQueryItem] {
        var out = [URLQueryItem(name: "sort", value: sort), URLQueryItem(name: "fdr", value: String(fdrHorizon))]
        func add(_ name: String, _ value: String) { out.append(URLQueryItem(name: name, value: value)) }
        switch period {
        case .season: break
        case .lastGameweeks(let n): add("gws", String(n))
        case .lastMatches(let n):
            add("gws", String(n))
            add("unit", "match")
        case .range(let from, let to): add("gws", "\(from)-\(to)")
        }
        if let position { add("position", position.rawValue) }
        if let club { add("club", String(club)) }
        if let minPrice { add("minPrice", String(minPrice)) }
        if let maxPrice { add("maxPrice", String(maxPrice)) }
        if let maxOwnership { add("maxOwn", String(maxOwnership)) }
        if minMinutes > 0 { add("minMinutes", String(minMinutes)) }
        if availableOnly { add("available", "1") }
        if let ids { add("ids", ids.sorted().map(String.init).joined(separator: ",")) }
        if !columns.isEmpty { add("cols", columns.joined(separator: ",")) }
        if let ascending { add("dir", ascending ? "asc" : "desc") }
        if per90 { add("per90", "1") }
        if let chart { add("chart", chart) }
        let text = search.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty { add("q", text) }
        return out
    }

    /// Filters set beyond position, club and search, for the Filters button.
    var extraFilters: Int {
        [minPrice != nil, maxPrice != nil, maxOwnership != nil, minMinutes > 0, availableOnly].filter { $0 }.count
    }
}

/// A screen of players, as the API takes one. `filters` is its own text, e.g. "minutes.ge.450".
struct ScreenerQuery: Hashable, Sendable {
    /// No filters at all, as opposed to the server's default screen.
    static let noFilters = "none"

    var position: Position?
    var filters: String
    var columns: [String]
    var sort: String
    var ascending: Bool

    init(_ preset: PlayerScreener.Preset) {
        position = preset.position
        filters = preset.f
        columns = preset.cols
        sort = preset.sort
        ascending = preset.dir == "asc"
    }

    init(_ query: PlayerScreener.Query) {
        position = query.position
        filters = Self.text(query.filters.map { ($0.key, $0.op, $0.value) })
        columns = query.cols
        sort = query.sort
        ascending = query.dir == "asc"
    }

    static func text(_ filters: [(key: String, op: String, value: Double)]) -> String {
        filters.isEmpty ? noFilters : filters.map { "\($0.key).\($0.op).\(number($0.value))" }.joined(separator: ",")
    }

    /// "450", "0.45": never "450.0" or an exponent.
    static func number(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...3)).locale(Locale(identifier: "en_GB")))
    }

    var items: [URLQueryItem] {
        (position.map { [URLQueryItem(name: "position", value: $0.rawValue)] } ?? []) + [
            URLQueryItem(name: "f", value: filters),
            URLQueryItem(name: "cols", value: columns.joined(separator: ",")),
            URLQueryItem(name: "sort", value: sort),
            URLQueryItem(name: "dir", value: ascending ? "asc" : "desc"),
        ]
    }
}

/// Best eleven, Free Hit teams, player insights, the screener and the comparison
/// (happy-backend-pal docs/mobile-player-tools-api.md). Public data, saved offline.
struct PlayerToolsRepository: Sendable {
    let client: APIClient
    let cache: ResponseCache

    func explorer(_ query: ExplorerQuery) -> CachedEndpoint<PlayerExplorer> {
        .init(client: client, cache: cache, path: "players/explorer", query: query.items)
    }

    /// Nil: the server's default screen.
    func screener(_ query: ScreenerQuery?) -> CachedEndpoint<PlayerScreener> {
        .init(client: client, cache: cache, path: "players/screener", query: query?.items ?? [])
    }

    func compare(_ ids: [Int]) -> CachedEndpoint<PlayerComparison> {
        .init(client: client, cache: cache, path: "players/compare",
              query: [URLQueryItem(name: "ids", value: ids.map(String.init).joined(separator: ","))])
    }

    func freeHit(budget: Double?) -> CachedEndpoint<FreeHitTeams> {
        .init(client: client, cache: cache, path: "projections/free-hit",
              query: budget.map { [URLQueryItem(name: "budget", value: String($0))] } ?? [])
    }

    func bestEleven(entryId: Int, gw: Int?) -> CachedEndpoint<BestEleven> {
        .init(client: client, cache: cache, path: "team/\(entryId)/best-eleven",
              query: gw.map { [URLQueryItem(name: "gw", value: String($0))] } ?? [])
    }
}

/// A plan's best eleven: the plan is this device's, so the request carries its identity.
struct DraftBestElevenEndpoint: LoadableEndpoint {
    let session: DeviceSession
    let cache: ResponseCache
    let draftId: String
    let gw: Int?

    private var path: String { "planner/drafts/\(draftId)/best-eleven" }
    private var key: String { "\(path)/gw-\(gw.map(String.init) ?? "next")" }

    func fetch(bypassCache: Bool) async throws -> Loaded<BestEleven> {
        let fetched = try await session.send("GET", path, query: gw.map { [URLQueryItem(name: "gw", value: String($0))] } ?? [],
                                             as: BestEleven.self)
        cache.write(fetched.raw, for: key)
        return Loaded(value: fetched.envelope.data, meta: fetched.envelope.meta, savedAt: nil)
    }

    func cached() -> Loaded<BestEleven>? {
        CachedEndpoint<BestEleven>(client: .production, cache: cache, path: key).cached()
    }
}
