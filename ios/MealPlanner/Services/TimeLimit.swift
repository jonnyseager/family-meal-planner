extension Task where Failure == Never {
    /// What it comes to, or nil if it takes longer than `limit`. It goes on by itself then, and may still
    /// change something later. A task group would go on waiting for a call that does not hear that it has
    /// been cancelled.
    func value(within limit: Duration) async -> Success? {
        let (answers, first) = AsyncStream.makeStream(of: Success?.self)
        Task<Void, Never> { first.yield(await value) }
        let timer = Task<Void, any Error> {
            try await Task<Never, Never>.sleep(for: limit)
            first.yield(nil)
        }
        defer { timer.cancel() }
        for await answer in answers { return answer }
        return nil
    }
}
