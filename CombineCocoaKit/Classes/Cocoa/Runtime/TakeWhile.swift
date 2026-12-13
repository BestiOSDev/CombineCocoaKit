import Combine

extension Publisher {
    
    func take(whileLifetimeOf object: AnyObject) -> Publishers.TakeWhileLifetime<Self> {
        return .init(upstream: self, object: object)
    }
    
    func take(while lifetime: Lifetime) -> Publishers.TakeWhileLifetime<Self> {
        return .init(upstream: self, lifetime: lifetime)
    }
}

extension Publishers {

    struct TakeWhileLifetime<Upstream>: Publisher where Upstream: Publisher {
        
        typealias Output = Upstream.Output
        typealias Failure = Upstream.Failure
        
        public let upstream: Upstream
        private let lifetime: Lifetime
        
        init(upstream: Upstream, lifetime: Lifetime) {
            self.upstream = upstream
            self.lifetime = lifetime
        }
        
        init(upstream: Upstream, object: AnyObject) {
            self.init(upstream: upstream, lifetime: Lifetime.of(object))
        }
        
        func receive<S>(subscriber: S) where S : Subscriber, Failure == S.Failure, Output == S.Input {
            let lifetimeEnd = PassthroughSubject<Void, Never>()
            let lifetimeSubscription = LifetimeSubscription()
            lifetimeSubscription.cancellable = lifetime.sink(receiveCompletion: { _ in
                lifetimeEnd.send(())
            }, receiveValue: { _ in
                lifetimeEnd.send(())
            })

            upstream
                .prefix(untilOutputFrom: lifetimeEnd)
                .handleEvents(
                    receiveCompletion: { _ in lifetimeSubscription.cancel() },
                    receiveCancel: { lifetimeSubscription.cancel() }
                )
                .subscribe(subscriber)
        }
    }
}

/// 把 lifetime 订阅留在下游订阅链上，下游 cancel 时一并取消。
private final class LifetimeSubscription {
    var cancellable: AnyCancellable?

    func cancel() {
        cancellable?.cancel()
        cancellable = nil
    }
}
