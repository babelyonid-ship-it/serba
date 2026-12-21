# frozen_string_literal: true

module PackageMetadata
  class AdvisoryDataObjectV3 < AdvisoryDataObject
    def self.cvss_v4(data)
      data.dig('advisory', 'cvss_v4')
    end
  end
end
