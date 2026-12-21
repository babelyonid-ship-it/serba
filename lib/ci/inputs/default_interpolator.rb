# frozen_string_literal: true

module Ci
  module Inputs
    ##
    # Interpolates a default value that references other inputs
    class DefaultInterpolator
      # Chained defaults can double in size at each step, so bound each interpolated value.
      MAX_BYTESIZE = 10.kilobytes

      attr_reader :inputs, :errors

      def initialize(value, current_inputs)
        @value = value
        @input_names = ::Gitlab::Ci::Config::Interpolation::Template.input_names(value).map(&:to_sym)
        # Unresolved raw params can be nested hashes that `Context` rejects, so pass only the referenced inputs.
        @inputs = current_inputs.symbolize_keys.slice(*@input_names)
        @errors = []
      end

      # @note On failure, returns nil and adds the reason to `errors`.
      def interpolated_value
        # Check the referenced values first, so an oversized result is never built.
        return too_large if referenced_bytesize > MAX_BYTESIZE

        template = ::Gitlab::Ci::Config::Interpolation::Template.new({ 'default' => value }, { inputs: inputs })
        return failed(template.errors.join(', ')) unless template.valid?

        result = template.interpolated.to_h['default']
        # The surrounding text and functions such as `posix_escape` add to the referenced values.
        return too_large if result.to_s.bytesize > MAX_BYTESIZE

        result
      rescue ::Gitlab::Ci::Config::Interpolation::Context::ContextTooComplexError
        failed('a referenced input value is nested too deeply')
      end

      private

      attr_reader :value, :input_names

      def referenced_bytesize
        input_names.sum { |input_name| inputs[input_name].to_s.bytesize }
      end

      def too_large
        errors.push("interpolated default value exceeds the maximum size of #{MAX_BYTESIZE} bytes")
        nil
      end

      def failed(reason)
        errors.push("unable to interpolate default value `#{value}`: #{reason}")
        nil
      end
    end
  end
end
