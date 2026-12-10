require "rbconfig"

module Etc
  VERSION = "1.4.6"

  SC_2_CHAR_TERM = 20
  SC_2_C_BIND = 18
  SC_2_C_DEV = 19
  SC_2_FORT_DEV = 21
  SC_2_FORT_RUN = 22
  SC_2_LOCALEDEF = 23
  SC_2_PBS = 59
  SC_2_PBS_ACCOUNTING = 60
  SC_2_PBS_CHECKPOINT = 61
  SC_2_PBS_LOCATE = 62
  SC_2_PBS_MESSAGE = 63
  SC_2_PBS_TRACK = 64
  SC_2_SW_DEV = 24
  SC_2_UPE = 25
  SC_2_VERSION = 17
  SC_ADVISORY_INFO = 65
  SC_AIO_LISTIO_MAX = 42
  SC_AIO_MAX = 43
  SC_AIO_PRIO_DELTA_MAX = 44
  SC_ARG_MAX = 1
  SC_ASYNCHRONOUS_IO = 28
  SC_ATEXIT_MAX = 107
  SC_BARRIERS = 66
  SC_BC_BASE_MAX = 9
  SC_BC_DIM_MAX = 10
  SC_BC_SCALE_MAX = 11
  SC_BC_STRING_MAX = 12
  SC_CHILD_MAX = 2
  SC_CLK_TCK = 3
  SC_CLOCK_SELECTION = 67
  SC_COLL_WEIGHTS_MAX = 13
  SC_CPUTIME = 68
  SC_DELAYTIMER_MAX = 45
  SC_EXPR_NEST_MAX = 14
  SC_FSYNC = 38
  SC_GETGR_R_SIZE_MAX = 70
  SC_GETPW_R_SIZE_MAX = 71
  SC_HOST_NAME_MAX = 72
  SC_IOV_MAX = 56
  SC_IPV6 = 118
  SC_JOB_CONTROL = 6
  SC_LINE_MAX = 15
  SC_LOGIN_NAME_MAX = 73
  SC_MAPPED_FILES = 47
  SC_MEMLOCK = 30
  SC_MEMLOCK_RANGE = 31
  SC_MEMORY_PROTECTION = 32
  SC_MESSAGE_PASSING = 33
  SC_MONOTONIC_CLOCK = 74
  SC_MQ_OPEN_MAX = 46
  SC_MQ_PRIO_MAX = 75
  SC_NGROUPS_MAX = 4
  SC_NPROCESSORS_CONF = 57
  SC_NPROCESSORS_ONLN = 58
  SC_OPEN_MAX = 5
  SC_PAGESIZE = 29
  SC_PAGE_SIZE = 29
  SC_PHYS_PAGES = 200
  SC_PRIORITIZED_IO = 34
  SC_PRIORITY_SCHEDULING = 35
  SC_RAW_SOCKETS = 119
  SC_READER_WRITER_LOCKS = 76
  SC_REALTIME_SIGNALS = 36
  SC_REGEXP = 77
  SC_RE_DUP_MAX = 16
  SC_RTSIG_MAX = 48
  SC_SAVED_IDS = 7
  SC_SEMAPHORES = 37
  SC_SEM_NSEMS_MAX = 49
  SC_SEM_VALUE_MAX = 50
  SC_SHARED_MEMORY_OBJECTS = 39
  SC_SHELL = 78
  SC_SIGQUEUE_MAX = 51
  SC_SPAWN = 79
  SC_SPIN_LOCKS = 80
  SC_SPORADIC_SERVER = 81
  SC_SS_REPL_MAX = 126
  SC_STREAM_MAX = 26
  SC_SYMLOOP_MAX = 120
  SC_SYNCHRONIZED_IO = 40
  SC_THREADS = 96
  SC_THREAD_ATTR_STACKADDR = 82
  SC_THREAD_ATTR_STACKSIZE = 83
  SC_THREAD_CPUTIME = 84
  SC_THREAD_DESTRUCTOR_ITERATIONS = 85
  SC_THREAD_KEYS_MAX = 86
  SC_THREAD_PRIORITY_SCHEDULING = 89
  SC_THREAD_PRIO_INHERIT = 87
  SC_THREAD_PRIO_PROTECT = 88
  SC_THREAD_PROCESS_SHARED = 90
  SC_THREAD_SAFE_FUNCTIONS = 91
  SC_THREAD_SPORADIC_SERVER = 92
  SC_THREAD_STACK_MIN = 93
  SC_THREAD_THREADS_MAX = 94
  SC_TIMEOUTS = 95
  SC_TIMERS = 41
  SC_TIMER_MAX = 52
  SC_TRACE = 97
  SC_TRACE_EVENT_FILTER = 98
  SC_TRACE_EVENT_NAME_MAX = 127
  SC_TRACE_INHERIT = 99
  SC_TRACE_LOG = 100
  SC_TRACE_NAME_MAX = 128
  SC_TRACE_SYS_MAX = 129
  SC_TRACE_USER_EVENT_MAX = 130
  SC_TTY_NAME_MAX = 101
  SC_TYPED_MEMORY_OBJECTS = 102
  SC_TZNAME_MAX = 27
  SC_V6_ILP32_OFF32 = 103
  SC_V6_ILP32_OFFBIG = 104
  SC_V6_LP64_OFF64 = 105
  SC_V6_LPBIG_OFFBIG = 106
  SC_VERSION = 8
  SC_XOPEN_CRYPT = 108
  SC_XOPEN_ENH_I18N = 109
  SC_XOPEN_REALTIME = 111
  SC_XOPEN_REALTIME_THREADS = 112
  SC_XOPEN_SHM = 113
  SC_XOPEN_STREAMS = 114
  SC_XOPEN_UNIX = 115
  SC_XOPEN_VERSION = 116
  PC_2_SYMLINKS = 15
  PC_ALLOC_SIZE_MIN = 16
  PC_ASYNC_IO = 17
  PC_CHOWN_RESTRICTED = 7
  PC_FILESIZEBITS = 18
  PC_LINK_MAX = 1
  PC_MAX_CANON = 2
  PC_MAX_INPUT = 3
  PC_NAME_MAX = 4
  PC_NO_TRUNC = 8
  PC_PATH_MAX = 5
  PC_PIPE_BUF = 6
  PC_PRIO_IO = 19
  PC_REC_INCR_XFER_SIZE = 20
  PC_REC_MAX_XFER_SIZE = 21
  PC_REC_MIN_XFER_SIZE = 22
  PC_REC_XFER_ALIGN = 23
  PC_SYMLINK_MAX = 24
  PC_SYNC_IO = 25
  PC_VDISABLE = 9
  CS_PATH = 1
  CS_POSIX_V6_ILP32_OFF32_CFLAGS = 2
  CS_POSIX_V6_ILP32_OFF32_LDFLAGS = 3
  CS_POSIX_V6_ILP32_OFF32_LIBS = 4
  CS_POSIX_V6_ILP32_OFFBIG_CFLAGS = 5
  CS_POSIX_V6_ILP32_OFFBIG_LDFLAGS = 6
  CS_POSIX_V6_ILP32_OFFBIG_LIBS = 7
  CS_POSIX_V6_LP64_OFF64_CFLAGS = 8
  CS_POSIX_V6_LP64_OFF64_LDFLAGS = 9
  CS_POSIX_V6_LP64_OFF64_LIBS = 10
  CS_POSIX_V6_LPBIG_OFFBIG_CFLAGS = 11
  CS_POSIX_V6_LPBIG_OFFBIG_LDFLAGS = 12
  CS_POSIX_V6_LPBIG_OFFBIG_LIBS = 13
  CS_POSIX_V6_WIDTH_RESTRICTED_ENVS = 14

  SYSCONF_NAMES = {
    1 => "ARG_MAX",
    2 => "CHILD_MAX",
    3 => "CLK_TCK",
    4 => "NGROUPS_MAX",
    5 => "OPEN_MAX",
    6 => "_POSIX_JOB_CONTROL",
    7 => "_POSIX_SAVED_IDS",
    8 => "_POSIX_VERSION",
    9 => "BC_BASE_MAX",
    10 => "BC_DIM_MAX",
    11 => "BC_SCALE_MAX",
    12 => "BC_STRING_MAX",
    13 => "COLL_WEIGHTS_MAX",
    14 => "EXPR_NEST_MAX",
    15 => "LINE_MAX",
    16 => "RE_DUP_MAX",
    17 => "_POSIX2_VERSION",
    18 => "_POSIX2_C_BIND",
    19 => "_POSIX2_C_DEV",
    20 => "_POSIX2_CHAR_TERM",
    21 => "_POSIX2_FORT_DEV",
    22 => "_POSIX2_FORT_RUN",
    23 => "_POSIX2_LOCALEDEF",
    24 => "_POSIX2_SW_DEV",
    25 => "_POSIX2_UPE",
    26 => "STREAM_MAX",
    27 => "TZNAME_MAX",
    28 => "_POSIX_ASYNCHRONOUS_IO",
    29 => "PAGESIZE",
    30 => "_POSIX_MEMLOCK",
    31 => "_POSIX_MEMLOCK_RANGE",
    32 => "_POSIX_MEMORY_PROTECTION",
    33 => "_POSIX_MESSAGE_PASSING",
    34 => "_POSIX_PRIORITIZED_IO",
    35 => "_POSIX_PRIORITY_SCHEDULING",
    36 => "_POSIX_REALTIME_SIGNALS",
    37 => "_POSIX_SEMAPHORES",
    38 => "_POSIX_FSYNC",
    39 => "_POSIX_SHARED_MEMORY_OBJECTS",
    40 => "_POSIX_SYNCHRONIZED_IO",
    41 => "_POSIX_TIMERS",
    42 => "AIO_LISTIO_MAX",
    43 => "AIO_MAX",
    44 => "AIO_PRIO_DELTA_MAX",
    45 => "DELAYTIMER_MAX",
    46 => "MQ_OPEN_MAX",
    47 => "_POSIX_MAPPED_FILES",
    48 => "RTSIG_MAX",
    49 => "SEM_NSEMS_MAX",
    50 => "SEM_VALUE_MAX",
    51 => "SIGQUEUE_MAX",
    52 => "TIMER_MAX",
    56 => "IOV_MAX",
    57 => "NPROCESSORS_CONF",
    58 => "NPROCESSORS_ONLN",
    59 => "_POSIX2_PBS",
    60 => "_POSIX2_PBS_ACCOUNTING",
    61 => "_POSIX2_PBS_CHECKPOINT",
    62 => "_POSIX2_PBS_LOCATE",
    63 => "_POSIX2_PBS_MESSAGE",
    64 => "_POSIX2_PBS_TRACK",
    65 => "_POSIX_ADVISORY_INFO",
    66 => "_POSIX_BARRIERS",
    67 => "_POSIX_CLOCK_SELECTION",
    68 => "_POSIX_CPUTIME",
    70 => "GETGR_R_SIZE_MAX",
    71 => "GETPW_R_SIZE_MAX",
    72 => "HOST_NAME_MAX",
    73 => "LOGIN_NAME_MAX",
    74 => "_POSIX_MONOTONIC_CLOCK",
    75 => "MQ_PRIO_MAX",
    76 => "_POSIX_READER_WRITER_LOCKS",
    77 => "_POSIX_REGEXP",
    78 => "_POSIX_SHELL",
    79 => "_POSIX_SPAWN",
    80 => "_POSIX_SPIN_LOCKS",
    81 => "_POSIX_SPORADIC_SERVER",
    82 => "_POSIX_THREAD_ATTR_STACKADDR",
    83 => "_POSIX_THREAD_ATTR_STACKSIZE",
    84 => "_POSIX_THREAD_CPUTIME",
    85 => "_POSIX_THREAD_DESTRUCTOR_ITERATIONS",
    87 => "_POSIX_THREAD_PRIO_INHERIT",
    88 => "_POSIX_THREAD_PRIO_PROTECT",
    89 => "_POSIX_THREAD_PRIORITY_SCHEDULING",
    90 => "_POSIX_THREAD_PROCESS_SHARED",
    91 => "_POSIX_THREAD_SAFE_FUNCTIONS",
    92 => "_POSIX_THREAD_SPORADIC_SERVER",
    95 => "_POSIX_TIMEOUTS",
    96 => "_POSIX_THREADS",
    97 => "_POSIX_TRACE",
    98 => "_POSIX_TRACE_EVENT_FILTER",
    99 => "_POSIX_TRACE_INHERIT",
    100 => "_POSIX_TRACE_LOG",
    101 => "TTY_NAME_MAX",
    102 => "_POSIX_TYPED_MEMORY_OBJECTS",
    103 => "_POSIX_V6_ILP32_OFF32",
    104 => "_POSIX_V6_ILP32_OFFBIG",
    105 => "_POSIX_V6_LP64_OFF64",
    106 => "_POSIX_V6_LPBIG_OFFBIG",
    107 => "ATEXIT_MAX",
    108 => "XOPEN_CRYPT",
    109 => "XOPEN_ENH_I18N",
    111 => "XOPEN_REALTIME",
    112 => "XOPEN_REALTIME_THREADS",
    113 => "XOPEN_SHM",
    114 => "XOPEN_STREAMS",
    115 => "XOPEN_UNIX",
    116 => "XOPEN_VERSION",
    118 => "_POSIX_IPV6",
    119 => "_POSIX_RAW_SOCKETS",
    120 => "SYMLOOP_MAX",
    126 => "_POSIX_SS_REPL_MAX",
    127 => "_POSIX_TRACE_EVENT_NAME_MAX",
    128 => "_POSIX_TRACE_NAME_MAX",
    129 => "_POSIX_TRACE_SYS_MAX",
    130 => "_POSIX_TRACE_USER_EVENT_MAX"
  }

  SYSCONF_FIXED = { 86 => 512, 93 => 16384, 94 => nil }

  SYSCONF_VARYING = [SC_CHILD_MAX, SC_OPEN_MAX, SC_STREAM_MAX, SC_TZNAME_MAX, SC_AIO_LISTIO_MAX, SC_AIO_MAX, SC_SEM_NSEMS_MAX, SC_TTY_NAME_MAX]

  CONFSTR_NAMES = {
    1 => "PATH",
    2 => "POSIX_V6_ILP32_OFF32_CFLAGS",
    3 => "POSIX_V6_ILP32_OFF32_LDFLAGS",
    4 => "POSIX_V6_ILP32_OFF32_LIBS",
    5 => "POSIX_V6_ILP32_OFFBIG_CFLAGS",
    6 => "POSIX_V6_ILP32_OFFBIG_LDFLAGS",
    7 => "POSIX_V6_ILP32_OFFBIG_LIBS",
    8 => "POSIX_V6_LP64_OFF64_CFLAGS",
    9 => "POSIX_V6_LP64_OFF64_LDFLAGS",
    10 => "POSIX_V6_LP64_OFF64_LIBS",
    11 => "POSIX_V6_LPBIG_OFFBIG_CFLAGS",
    12 => "POSIX_V6_LPBIG_OFFBIG_LDFLAGS",
    13 => "POSIX_V6_LPBIG_OFFBIG_LIBS",
    14 => "POSIX_V6_WIDTH_RESTRICTED_ENVS"
  }

  Passwd = Struct.new(:name, :passwd, :uid, :gid, :gecos, :dir, :shell, :change, :uclass, :expire)
  Group = Struct.new(:name, :passwd, :gid, :mem)

  @passwd_entries = nil
  @passwd_index = 0
  @passwd_iterating = false
  @group_entries = nil
  @group_index = 0
  @group_iterating = false
  @sysconf_values = {}
  @confstr_values = {}
  @uname_values = nil

  class << Passwd
    include Enumerable

    def each(&block)
      return to_enum(:each) unless block
      Etc.passwd(&block)
      self
    end

    def inspect
      super
    end
  end

  class << Group
    include Enumerable

    def each(&block)
      return to_enum(:each) unless block
      Etc.group(&block)
      self
    end

    def inspect
      super
    end
  end

  def self.shell_quote(str)
    "'" + str.gsub("'") { "'\\''" } + "'"
  end

  def self.integer_arg(value)
    return value if value.is_a?(Integer)
    return value.to_i if value.is_a?(Float)
    raise TypeError, "no implicit conversion of #{value.nil? ? 'nil' : value.class} into Integer"
  end

  def self.string_arg(value)
    unless value.is_a?(String)
      raise TypeError, "no implicit conversion of #{value.nil? ? 'nil' : value.class} into String"
    end
    raise ArgumentError, "string contains null byte" if value.include?("\0")
    value
  end

  def self.unsigned_id(value)
    value & 0xFFFFFFFF
  end

  def self.records(category, *query)
    cmd = "dscacheutil -q #{category}"
    cmd += " -a #{query[0]} #{shell_quote(query[1].to_s)}" unless query.empty?
    `#{cmd} 2>/dev/null`.split("\n\n").map do |block|
      fields = {}
      block.split("\n").each do |line|
        i = line.index(":")
        next unless i
        fields[line[0, i]] = line[(i + 1)..-1].sub(/\A /, "")
      end
      fields
    end
  end

  def self.passwd_entry(fields)
    Passwd.new(fields["name"], fields["password"], unsigned_id(fields["uid"].to_i),
      unsigned_id(fields["gid"].to_i), fields["gecos"], fields["dir"], fields["shell"], 0, "", 0)
  end

  def self.group_entry(fields)
    Group.new(fields["name"], fields["password"], unsigned_id(fields["gid"].to_i),
      (fields["users"] || "").split(" "))
  end

  def self.getpwuid(uid = Process.uid)
    uid = integer_arg(uid)
    found = records("user", "uid", unsigned_id(uid)).first
    raise ArgumentError, "can't find user for #{uid}" unless found
    passwd_entry(found)
  end

  def self.getpwnam(name)
    name = string_arg(name)
    found = records("user", "name", name).first
    raise ArgumentError, "can't find user for #{name}" unless found
    passwd_entry(found)
  end

  def self.getgrgid(gid = Process.gid)
    gid = integer_arg(gid)
    found = records("group", "gid", unsigned_id(gid)).first
    raise ArgumentError, "can't find group for #{gid}" unless found
    group_entry(found)
  end

  def self.getgrnam(name)
    name = string_arg(name)
    found = records("group", "name", name).first
    raise ArgumentError, "can't find group for #{name}" unless found
    group_entry(found)
  end

  def self.setpwent
    @passwd_entries = nil
    @passwd_index = 0
    nil
  end

  def self.endpwent
    @passwd_entries = nil
    @passwd_index = 0
    nil
  end

  def self.getpwent
    @passwd_entries ||= records("user").map { |fields| passwd_entry(fields) }
    entry = @passwd_entries[@passwd_index]
    @passwd_index += 1 if entry
    entry
  end

  def self.passwd
    return getpwent unless block_given?
    raise RuntimeError, "parallel passwd iteration" if @passwd_iterating
    @passwd_iterating = true
    begin
      setpwent
      while (entry = getpwent)
        yield entry
      end
    ensure
      endpwent
      @passwd_iterating = false
    end
    nil
  end

  def self.setgrent
    @group_entries = nil
    @group_index = 0
    nil
  end

  def self.endgrent
    @group_entries = nil
    @group_index = 0
    nil
  end

  def self.getgrent
    @group_entries ||= records("group").map { |fields| group_entry(fields) }
    entry = @group_entries[@group_index]
    @group_index += 1 if entry
    entry
  end

  def self.group
    return getgrent unless block_given?
    raise RuntimeError, "parallel group iteration" if @group_iterating
    @group_iterating = true
    begin
      setgrent
      while (entry = getgrent)
        yield entry
      end
    ensure
      endgrent
      @group_iterating = false
    end
    nil
  end

  def self.getconf(name)
    `getconf #{name} 2>/dev/null`.chomp
  end

  def self.invalid_argument(function)
    error = Errno::EINVAL.new(function)
    text = "Invalid argument - #{function}"
    error.define_singleton_method(:to_s) { text }
    error.define_singleton_method(:message) { text }
    error
  end

  def self.sysconf(name)
    raise TypeError, "no implicit conversion from nil to integer" if name.nil?
    name = integer_arg(name)
    return SYSCONF_FIXED[name] if SYSCONF_FIXED.key?(name)
    return @sysconf_values[name] if @sysconf_values.key?(name)
    value = sysconf_lookup(name)
    @sysconf_values[name] = value unless SYSCONF_VARYING.include?(name)
    value
  end

  def self.sysconf_lookup(name)
    return `sysctl -n hw.memsize`.to_i / sysconf(SC_PAGESIZE) if name == SC_PHYS_PAGES
    conf_name = SYSCONF_NAMES[name]
    raise invalid_argument("sysconf") unless conf_name
    value = getconf(conf_name)
    value == "undefined" ? nil : value.to_i
  end

  def self.confstr(name)
    name = integer_arg(name)
    conf_name = CONFSTR_NAMES[name]
    raise invalid_argument("confstr") unless conf_name
    @confstr_values[name] ||= getconf(conf_name)
  end

  def self.getlogin
    login = `logname 2>/dev/null`.chomp
    login = ENV["USER"] if login.empty?
    login
  end

  def self.nprocessors
    sysconf(SC_NPROCESSORS_ONLN)
  end

  def self.sysconfdir
    RbConfig::CONFIG["sysconfdir"]
  end

  def self.systmpdir
    getconf("DARWIN_USER_TEMP_DIR")
  end

  def self.uname
    @uname_values ||= {
      sysname: uname_field("s"),
      release: uname_field("r"),
      version: uname_field("v"),
      machine: uname_field("m")
    }
    {
      sysname: @uname_values[:sysname],
      nodename: uname_field("n"),
      release: @uname_values[:release],
      version: @uname_values[:version],
      machine: @uname_values[:machine]
    }
  end

  def self.uname_field(flag)
    `/usr/bin/env -i /usr/bin/uname -#{flag}`.chomp
  end
end
