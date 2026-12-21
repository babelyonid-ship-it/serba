# frozen_string_literal: true

class Identity < ApplicationRecord
  extend ::Gitlab::Utils::Override

  include Sortable
  include CaseSensitivity
  include Cells::Claimable

  cells_claims_scope do
    where.not(provider: Authn::IdentityClaimRules::PROVIDER_WITHOUT_CLAIMS).where.not(extern_uid: [nil, ''])
  end

  cells_claims_attribute :extern_uid,
    type: CLAIMS_CLAIM_TYPE::CLAIM_TYPE_IDENTITY,
    with: :provider,
    feature_flag: :cells_claims_identities,
    if: ->(_identity, value) { Authn::IdentityClaimRules.new(**value).accept? }

  cells_claims_metadata subject_type: CLAIMS_SUBJECT_TYPE::USER, subject_key: :user_id

  EXTERN_UID_TAKEN_MESSAGE =
    "has already been taken. Please contact your administrator to generate a unique extern_uid / NameID"

  belongs_to :user, optional: false

  validates :provider, presence: true
  validates :extern_uid, allow_blank: true, uniqueness: {
    scope: UniquenessScopes.scopes,
    case_sensitive: false,
    message: EXTERN_UID_TAKEN_MESSAGE
  }

  validates :user, uniqueness: { scope: UniquenessScopes.scopes }

  before_save :ensure_normalized_extern_uid, if: :extern_uid_changed?
  after_destroy :clear_user_synced_attributes, if: :user_synced_attributes_metadata_from_provider?

  scope :for_user, ->(user) { where(user: user) }
  scope :for_user_ids, ->(user_ids) { where(user_id: user_ids) }
  scope :with_provider, ->(provider) { where(provider: provider) }
  scope :with_extern_uid, ->(provider, extern_uid) do
    iwhere(extern_uid: normalize_uid(provider, extern_uid)).with_provider(provider)
  end
  scope :with_any_extern_uid, ->(provider) do
    where.not(extern_uid: nil).with_provider(provider)
  end

  def ldap?
    Gitlab::Auth::OAuth::Provider.ldap_provider?(provider)
  end

  # @note When another cell holds the claim, the person gets the message of the uniqueness validation.
  override :handle_grpc_error
  def handle_grpc_error(error)
    return super unless error.code == GRPC::Core::StatusCodes::ALREADY_EXISTS

    errors.add(:extern_uid, :taken, message: EXTERN_UID_TAKEN_MESSAGE)
  end

  def self.normalize_uid(provider, uid)
    if Gitlab::Auth::OAuth::Provider.ldap_provider?(provider)
      Gitlab::Auth::Ldap::Person.normalize_dn(uid)
    else
      uid.to_s
    end
  end

  private

  def ensure_normalized_extern_uid
    return if extern_uid.nil?

    self.extern_uid = Identity.normalize_uid(provider, extern_uid)
  end

  def user_synced_attributes_metadata_from_provider?
    user.user_synced_attributes_metadata&.provider == provider
  end

  def clear_user_synced_attributes
    user.user_synced_attributes_metadata&.destroy
  end
end

Identity.prepend_mod_with('Identity')
