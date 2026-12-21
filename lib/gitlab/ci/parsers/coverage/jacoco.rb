# frozen_string_literal: true

module Gitlab
  module Ci
    module Parsers
      module Coverage
        class Jacoco
          InvalidXMLError = Class.new(Gitlab::Ci::Parsers::ParserError)
          FeatureDisabledError = Class.new(Gitlab::Ci::Parsers::ParserError)
          InvalidLineInformationError = Class.new(Gitlab::Ci::Parsers::ParserError)

          def parse!(xml_data, coverage_report, merge_request_paths:, worktree_paths:, **_kwargs)
            # Nokogiri's SAX parser raises a bare RuntimeError on empty input
            return if xml_data.blank?

            document = Documents::JacocoDocument.new(
              coverage_report,
              merge_request_paths,
              worktree_paths: worktree_paths
            )

            Nokogiri::XML::SAX::Parser.new(document).parse(xml_data)
          end
        end
      end
    end
  end
end
