# frozen_string_literal: true

module XZ
  # This is an internal API not meant for users of ruby-xz.
  # This mixin modules defines some helper functions on top
  # of Fiddle's functionality.
  module FiddleHelper # :nodoc:
    # Define constants that have numeric constants assigned as if
    # it was a C enum definition. You can specificy values explicitely
    # or rely on the implicit incrementation; the first implicit value
    # is zero.
    #
    # Example:
    #
    #   enum :FOO, :BAR, 5, :BAZ
    #
    # This defines a constant FOO with value 0, BAR with value 5, BAZ
    # with value 6.
    def enum(*args)
      next_val = 0 # First value of an enum is 0 in C
      args.each_cons(2) do |val1, val2|
        next if val1.respond_to?(:to_int)

        value = val2.respond_to?(:to_int) ? val2.to_int : next_val
        const_set(val1, value)
        next_val = value + 1
      end
      const_set(args.last, next_val) unless args.last.respond_to?(:to_int)
      nil
    end

    # Try loading any of the given names as a shared
    # object. Raises Fiddle::DLError if none can
    # be opened.
    def dlloadanyof(*names)
      names.each do |name|
        dlload(name)
      rescue Fiddle::DLError
      # Continue with next one
      else
        # Success
        return name
      end

      raise Fiddle::DLError, "Failed to open any of these shared object files: #{names.join(', ')}"
    end
  end
end
