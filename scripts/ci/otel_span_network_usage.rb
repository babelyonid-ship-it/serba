# frozen_string_literal: true

require 'socket'

class OtelSpanNetworkUsage
  PREFIX = 'gitlab.cicd.network.'
  MAX_BYTES = 32_768
  # OTLP int values are signed 64-bit; a larger value would invalidate the whole span payload.
  MAX_INT64 = (1 << 63) - 1

  STATUS_UNSUPPORTED_PLATFORM = 'unsupported_platform'
  STATUS_NO_ACTIVE_INTERFACE = 'no_active_interface'
  STATUS_MULTIPLE_ACTIVE_INTERFACES = 'multiple_active_interfaces'
  STATUS_INVENTORY_MISMATCH = 'inventory_mismatch'
  STATUS_INVALID_COUNTERS = 'invalid_counters'
  STATUS_IDENTITY_CHANGED = 'identity_changed'
  STATUS_COUNTER_RESET = 'counter_reset'
  STATUS_MISSING_SNAPSHOT = 'missing_snapshot'
  STATUSES = [
    STATUS_UNSUPPORTED_PLATFORM,
    STATUS_NO_ACTIVE_INTERFACE,
    STATUS_MULTIPLE_ACTIVE_INTERFACES,
    STATUS_INVENTORY_MISMATCH,
    STATUS_INVALID_COUNTERS,
    STATUS_IDENTITY_CHANGED,
    STATUS_COUNTER_RESET,
    STATUS_MISSING_SNAPSHOT
  ].freeze

  def initialize(counters_file: '/proc/net/dev', namespace_file: '/proc/self/ns/net')
    @counters_file = counters_file
    @namespace_file = namespace_file
  end

  def snapshot
    return status_snapshot(STATUS_UNSUPPORTED_PLATFORM) unless RUBY_PLATFORM.include?('linux')

    namespace = namespace_identity
    interfaces = inventory
    # Inactive interfaces, such as tunnels added by kernel modules, carry no traffic and would make selection ambiguous.
    eligible = interfaces.select { |_, _, loopback, up| up && !loopback }
    return status_snapshot(STATUS_NO_ACTIVE_INTERFACE) if eligible.empty?
    return status_snapshot(STATUS_MULTIPLE_ACTIVE_INTERFACES) if eligible.size > 1

    name = eligible.first.first
    counters = read_counters
    return status_snapshot(STATUS_INVENTORY_MISMATCH) if counters.keys.sort != interfaces.map(&:first).sort
    return status_snapshot(STATUS_INVENTORY_MISMATCH) if interfaces != inventory

    receive_bytes, transmit_bytes = counters.fetch(name)
    return status_snapshot(STATUS_INVALID_COUNTERS) unless counter?(receive_bytes) && counter?(transmit_bytes)

    {
      'identity' => [namespace, interfaces],
      'interface_name' => name,
      'receive_bytes' => receive_bytes,
      'transmit_bytes' => transmit_bytes
    }
  rescue SystemCallError, IOError, ArgumentError
    status_snapshot(STATUS_INVALID_COUNTERS)
  end

  def attributes(previous, current)
    reason = omission_status(previous, current)
    return status_attributes(reason) if reason

    {
      "#{PREFIX}receive_bytes" => current['receive_bytes'] - previous['receive_bytes'],
      "#{PREFIX}transmit_bytes" => current['transmit_bytes'] - previous['transmit_bytes'],
      "#{PREFIX}scope" => 'current_network_namespace',
      "#{PREFIX}interface.name" => current['interface_name']
    }
  end

  private

  def omission_status(previous, current)
    return STATUS_MISSING_SNAPSHOT unless previous.is_a?(Hash) && current.is_a?(Hash)

    snapshot_status = recorded_status(previous) || recorded_status(current)
    return snapshot_status if snapshot_status
    return STATUS_MISSING_SNAPSHOT unless previous['identity'] && current['identity']
    return STATUS_IDENTITY_CHANGED if previous['identity'] != current['identity']

    counter_status(previous, current)
  end

  def recorded_status(snapshot)
    status = snapshot['status']
    status if STATUSES.include?(status)
  end

  def counter_status(previous, current)
    pairs = %w[receive_bytes transmit_bytes].map { |key| [previous[key], current[key]] }
    return STATUS_INVALID_COUNTERS unless pairs.flatten(1).all? { |value| counter?(value) }
    return STATUS_COUNTER_RESET if pairs.any? { |start, finish| finish < start }

    nil
  end

  def status_snapshot(status)
    { 'status' => status }
  end

  def status_attributes(status)
    { "#{PREFIX}status" => status }
  end

  def counter?(value)
    value.is_a?(Integer) && value.between?(0, MAX_INT64)
  end

  def namespace_identity
    stat = File.stat(@namespace_file)
    [stat.dev, stat.ino]
  end

  def inventory
    Socket.getifaddrs.map do |interface|
      flags = interface.flags
      [interface.name, interface.ifindex, (flags & Socket::IFF_LOOPBACK) != 0, (flags & Socket::IFF_UP) != 0]
    end.uniq.sort
  end

  def read_counters
    # IO#read(length) returns nil at EOF, which is what an empty file produces.
    text = File.open(@counters_file) { |file| file.read(MAX_BYTES + 1).to_s }
    raise ArgumentError if text.bytesize > MAX_BYTES

    rows = text.lines.drop(2)
    raise ArgumentError if rows.empty?

    rows.to_h do |line|
      name, fields = line.strip.split(':', 2)
      values = fields.to_s.split
      raise ArgumentError unless values.size == 16 && values.all? { |value| value.match?(/\A[0-9]+\z/) }

      [name, [Integer(values[0], 10), Integer(values[8], 10)]]
    end
  end
end
