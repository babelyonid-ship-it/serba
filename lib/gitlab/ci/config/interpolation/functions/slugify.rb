# frozen_string_literal: true

module Gitlab
  module Ci
    class Config
      module Interpolation
        module Functions
          class Slugify < Base
            def self.function_expression_pattern
              /^#{name}$/
            end

            def self.name
              'slugify'
            end

            def execute(input_value)
              unless input_value.is_a?(String)
                error("invalid input type: #{self.class.name} can only be used with string inputs")
                return
              end

              Gitlab::Utils.slugify(input_value)
            end
          end
        end
      end
    end
  end
end
