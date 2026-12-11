class Time
  alias_method :tv_sec, :to_i
  alias_method :tv_usec, :usec
  alias_method :tv_nsec, :nsec
end
