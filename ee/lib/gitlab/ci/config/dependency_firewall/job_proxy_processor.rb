# frozen_string_literal: true

module Gitlab
  module Ci
    class Config
      module DependencyFirewall
        # Wraps each script job with the job proxy's bootstrap (before_script) and summary (after_script).
        class JobProxyProcessor < ::Security::DependencyFirewall::JobInjection::Processor; end
      end
    end
  end
end
