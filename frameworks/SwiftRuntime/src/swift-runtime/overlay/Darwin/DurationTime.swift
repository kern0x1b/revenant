extension timeval {
  public init(_ duration: Duration) {
    let (seconds, attoseconds) = duration.components
    self.init(tv_sec: Int(seconds), tv_usec: Int32(attoseconds / 1_000_000_000_000))
  }
}

extension Duration {
  public init(_ tv: timeval) {
    self = .seconds(Int64(tv.tv_sec)) + .microseconds(Int64(tv.tv_usec))
  }
}

extension timespec {
  public init(_ duration: Duration) {
    let (seconds, attoseconds) = duration.components
    self.init(tv_sec: Int(seconds), tv_nsec: Int(attoseconds / 1_000_000_000))
  }
}

extension Duration {
  public init(_ ts: timespec) {
    self = .seconds(Int64(ts.tv_sec)) + .nanoseconds(Int64(ts.tv_nsec))
  }
}
