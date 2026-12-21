# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Packages::Debian::GenerateDistributionKeyService, feature_category: :package_registry do
  let(:params) { {} }

  let(:response) { subject.execute }

  subject { described_class.new(params: params) }

  it 'returns an Hash', :aggregate_failures do
    expect(GPGME::Ctx).to receive(:new).with(
      armor: true, offline: true, pinentry_mode: GPGME::PINENTRY_MODE_LOOPBACK, password: kind_of(String)
    ).and_call_original
    expect(User).to receive(:random_password).with(no_args).and_call_original

    payload = response.payload
    expect(response).to be_a ServiceResponse
    expect(payload.keys).to contain_exactly(:private_key, :public_key, :fingerprint, :passphrase)
    expect(payload[:private_key]).to start_with('-----BEGIN PGP PRIVATE KEY BLOCK-----')
    expect(payload[:public_key]).to start_with('-----BEGIN PGP PUBLIC KEY BLOCK-----')
    expect(payload[:fingerprint].length).to eq(40)
    expect(payload[:passphrase].length).to be > 10
  end

  context 'with a passphrase containing spaces and shell characters' do
    let(:passphrase) { 'pa ss;$word' }
    let(:params) { { passphrase: passphrase } }

    def sign_with(password)
      payload = response.payload

      Gitlab::Gpg.using_tmp_keychain do
        GPGME::Ctx.new(
          armor: true, offline: true, pinentry_mode: GPGME::PINENTRY_MODE_LOOPBACK, password: password
        ) do |ctx|
          ctx.import(GPGME::Data.from_str(payload[:public_key]))
          ctx.import(GPGME::Data.from_str(payload[:private_key]))
          signed = GPGME::Data.new
          ctx.sign(GPGME::Data.from_str('content'), signed, GPGME::GPGME_SIG_MODE_CLEAR)
          signed.to_s
        end
      end
    end

    it 'protects the private key with the passphrase', :aggregate_failures do
      wrong_passphrase = 'not the passphrase'

      expect(response).to be_success
      expect(response.payload[:passphrase]).to eq(passphrase)
      expect(sign_with(passphrase)).to start_with('-----BEGIN PGP SIGNED MESSAGE-----')
      expect { sign_with(wrong_passphrase) }.to raise_error(GPGME::Error::BadPassphrase)
    end
  end

  context 'with invalid passphrase parameter' do
    let(:params) { { passphrase: "k\n%pubring /tmp/file" } }

    it 'returns the error', :aggregate_failures do
      expect(GPGME::Ctx).not_to receive(:new)
      expect(response).to be_error.and have_attributes(
        message: 'Passphrase contains invalid characters',
        reason: :invalid_passphrase
      )
    end
  end
end
