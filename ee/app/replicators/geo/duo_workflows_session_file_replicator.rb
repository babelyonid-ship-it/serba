# frozen_string_literal: true

module Geo
  class DuoWorkflowsSessionFileReplicator < Gitlab::Geo::Replicator
    include ::Geo::BlobReplicatorStrategy

    def self.model
      ::Ai::DuoWorkflows::SessionFile
    end

    def self.replicable_title
      s_('Geo|Duo Workflows Session File')
    end

    def self.replicable_title_plural
      s_('Geo|Duo Workflows Session Files')
    end

    def carrierwave_uploader
      model_record.file
    end
  end
end
