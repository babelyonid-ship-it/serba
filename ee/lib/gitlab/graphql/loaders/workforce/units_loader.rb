# frozen_string_literal: true

module Gitlab
  module Graphql
    module Loaders
      module Workforce
        # Loads the units of every hierarchy in a query with one JOIN LATERAL, keeping keyset pagination per hierarchy.
        class UnitsLoader < LazyRelationLoader
          self.model = ::Workforce::Hierarchy
          self.association = :units

          def relation(type:, ids: nil, **)
            units = base_relation.with_unit_type(type).ordered_by_id

            ids ? units.id_in(ids) : units
          end
        end
      end
    end
  end
end
