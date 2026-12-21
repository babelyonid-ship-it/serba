# frozen_string_literal: true

class LicensesFinder
  def initialize(user, id: nil)
    @user = user
    @id = id
  end

  def execute
    raise Gitlab::Access::AccessDeniedError unless Ability.allowed?(user, :read_licenses)

    items = License.all
    items = by_id(items)

    items.recent
  end

  private

  attr_reader :id, :user

  def by_id(items)
    return items unless id

    items.id_in(id)
  end
end
