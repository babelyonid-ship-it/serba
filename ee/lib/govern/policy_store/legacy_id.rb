# frozen_string_literal: true

module Govern
  module PolicyStore
    # Policy ids are opaque strings in GraphQL and in REST path parameters, but the
    # gem still stores integers and REST responses still return them. Temporary:
    # removed when policy-platform UUIDs replace the gem's ids,
    # https://gitlab.com/gitlab-org/gitlab/-/work_items/644744.
    module LegacyId
      PATTERN = /\A\d+\z/
    end
  end
end
