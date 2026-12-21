# frozen_string_literal: true

class AddMldsa44Ed25519KeyRestrictionToApplicationSettings < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  # @note NULL means unset. The model computes the default, which differs in FIPS mode.
  def change
    add_column :application_settings, :mldsa44_ed25519_key_restriction, :integer
  end
end
