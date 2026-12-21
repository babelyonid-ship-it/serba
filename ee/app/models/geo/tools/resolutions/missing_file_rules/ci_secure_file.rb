# frozen_string_literal: true

module Geo
  module Tools
    module Resolutions
      module MissingFileRules
        # key_data stays in the recovery dump: it is the only key that decrypts the file, so a row
        # restored from the dump can read the file again if the file is recovered from storage.
        # A secure file with no project is kept: the project's loose foreign key deletes it.
        class CiSecureFile < Default
          def self.type_name
            'ci_secure_file'
          end

          def self.model
            ::Ci::SecureFile
          end

          def keep?(record)
            project_path(record).nil?
          end

          def keeps_records?
            true
          end

          def preload
            [{ project: :route }]
          end

          def describe(record)
            line = "Ci::SecureFile ##{record.id} (#{record.name})"
            path = project_path(record)
            line << " in #{path}" if path

            return line unless keep?(record)

            "#{line} kept: #{keep_reason(record)}"
          end

          def dump_extras(record)
            { project_path: project_path(record) }
          end

          private

          def keep_reason(_record)
            "has no associated project."
          end
        end
      end
    end
  end
end
