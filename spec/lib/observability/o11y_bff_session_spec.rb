# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Observability::O11yBffSession, feature_category: :observability do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:group) { create(:group) }
  let_it_be(:owner) { create(:user) }
  let_it_be(:maintainer) { create(:user) }
  let_it_be(:developer) { create(:user) }

  let_it_be(:o11y_application) { create(:oauth_application) }

  let(:o11y_settings) do
    instance_double(
      Observability::GroupO11ySetting,
      o11y_service_url: 'https://o11y.example.com',
      group: group
    )
  end

  let(:assertion) { { id_token: 'signed.id.token' } }

  let(:success_body) do
    Gitlab::Json.dump({ 'data' => { 'accessToken' => 'access_jwt_1', 'refreshToken' => 'refresh_jwt_1' } })
  end

  let(:success_response) { instance_double(HTTParty::Response, code: 200, body: success_body) }
  let(:mint_counter) { instance_double(Prometheus::Client::Counter, increment: nil) }

  let(:user) { owner }
  let(:access_resource) { group }

  subject(:service) do
    described_class.new(o11y_settings: o11y_settings, user: user, access_resource: access_resource)
  end

  shared_examples 'a recorded mint' do |outcome:, role:, upstream_status: nil|
    it "logs and counts the #{outcome} outcome", :aggregate_failures do
      service.generate_tokens

      expect(Gitlab::AuthLogger).to have_received(:info).once.with({
        message: 'Observability BFF session mint',
        Labkit::Fields::CLASS_NAME => described_class.name,
        Labkit::Fields::GL_USER_ID => user.id,
        Labkit::Fields::GL_NAMESPACE_ID => group.id,
        Labkit::Fields::HTTP_STATUS_CODE => upstream_status,
        access_resource_type: access_resource.class.name,
        access_resource_id: access_resource.id,
        o11y_host: 'o11y.example.com',
        o11y_role: role,
        outcome: outcome
      }.compact)
      expect(mint_counter).to have_received(:increment).once.with({ outcome: outcome, role: role || 'none' })
    end
  end

  before_all do
    group.add_owner(owner)
    group.add_maintainer(maintainer)
    group.add_developer(developer)
  end

  before do
    allow(Gitlab::CurrentSettings).to receive(:o11y_oauth_application).and_return(o11y_application)
    allow(Gitlab::Metrics).to receive(:counter).and_call_original
    allow(Gitlab::Metrics).to receive(:counter)
      .with(:gitlab_observability_bff_session_mints_total, anything)
      .and_return(mint_counter)
    allow(Gitlab::AuthLogger).to receive(:info)

    # Isolate the Doorkeeper/OIDC minting seam.
    allow(service).to receive(:mint_gitlab_assertion).and_return(assertion)
  end

  describe '#generate_tokens' do
    context 'when the SigNoz exchange succeeds' do
      before do
        allow(Gitlab::HTTP).to receive(:post).and_return(success_response)
      end

      it 'POSTs the assertion to the SigNoz BFF endpoint with the expected payload' do
        expect(Gitlab::HTTP).to receive(:post).with(
          'https://o11y.example.com/api/v1/complete/gitlab/bff',
          hash_including(
            body: a_string_including('"idToken":"signed.id.token"')
              .and(a_string_including('"ref":"https://o11y.example.com"'))
          )
        ).and_return(success_response)

        service.generate_tokens
      end

      it 'does not send role as a sibling request field' do
        # role travels as a signed id_token claim (see #mint_gitlab_assertion),
        # never as an unsigned request body field -- see
        # https://gitlab.com/gitlab-org/embody-team/experimental-observability/documentation/-/work_items/159
        expect(Gitlab::HTTP).to receive(:post) do |_url, options|
          expect(Gitlab::Json::SafeParser.parse(options[:body])).not_to have_key('role')
          success_response
        end

        service.generate_tokens
      end

      it 'does not include orgId, domainId, or accessToken in the payload' do
        expect(Gitlab::HTTP).to receive(:post) do |_url, options|
          expect(options[:body]).not_to include('orgId')
          expect(options[:body]).not_to include('domainId')
          expect(options[:body]).not_to include('accessToken')
          success_response
        end

        service.generate_tokens
      end

      it 'returns the per-user tokens' do
        expect(service.generate_tokens).to eq(accessJwt: 'access_jwt_1', refreshJwt: 'refresh_jwt_1')
      end

      it_behaves_like 'a recorded mint', outcome: 'success', role: 'ADMIN', upstream_status: 200

      it 'never logs the id_token or the returned session tokens' do
        service.generate_tokens

        expect(Gitlab::AuthLogger).to have_received(:info) do |payload|
          expect(Gitlab::Json.dump(payload)).not_to include(assertion[:id_token], 'access_jwt_1', 'refresh_jwt_1')
        end
      end
    end

    context 'when mapping access levels to SigNoz roles' do
      before do
        allow(Gitlab::HTTP).to receive(:post).and_return(success_response)
      end

      where(:member, :expected_role) do
        ref(:owner)      | 'ADMIN'
        ref(:maintainer) | 'EDITOR'
        ref(:developer)  | 'EDITOR'
      end

      with_them do
        let(:user) { member }

        it 'passes the expected role into mint_gitlab_assertion, to be signed into the id_token' do
          # role is signed into the id_token by mint_gitlab_assertion (see
          # #signed_id_token) rather than sent as a plaintext request field,
          # so we assert on the argument passed to the minting seam instead
          # of inspecting the outgoing HTTP body -- see
          # https://gitlab.com/gitlab-org/embody-team/experimental-observability/documentation/-/work_items/159
          expect(service).to receive(:mint_gitlab_assertion).with(expected_role).and_return(assertion)

          service.generate_tokens
        end
      end

      context 'when the user has access through an ancestor group membership' do
        let_it_be(:subgroup) { create(:group, parent: group) }

        let(:user) { maintainer }
        let(:access_resource) { subgroup }

        it 'resolves the role through the inherited membership' do
          expect(service).to receive(:mint_gitlab_assertion).with('EDITOR').and_return(assertion)

          service.generate_tokens
        end
      end

      context 'when the user has access through a group share' do
        let_it_be(:invited_group) { create(:group) }
        let_it_be(:shared_user) { create(:user) }

        let(:user) { shared_user }

        before_all do
          invited_group.add_maintainer(shared_user)
          create(:group_group_link, :developer, shared_group: group, shared_with_group: invited_group)
        end

        it 'resolves the role capped at the group-share access level' do
          expect(service).to receive(:mint_gitlab_assertion).with('EDITOR').and_return(assertion)

          service.generate_tokens
        end
      end

      context 'when access_resource is a project' do
        let_it_be(:project) { create(:project, group: group) }

        let(:user) { maintainer }
        let(:access_resource) { project }

        it 'resolves the role through the project team' do
          expect(service).to receive(:mint_gitlab_assertion).with('EDITOR').and_return(assertion)

          service.generate_tokens
        end

        it_behaves_like 'a recorded mint', outcome: 'success', role: 'EDITOR', upstream_status: 200
      end

      context 'when the user has less than Developer access' do
        let_it_be(:reporter) { create(:user) }

        let(:user) { reporter }

        before_all do
          group.add_reporter(reporter)
        end

        it 'tracks an UnexpectedRoleError distinctly and returns an empty hash' do
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(instance_of(described_class::UnexpectedRoleError), user_id: reporter.id)
          expect(Gitlab::ErrorTracking).not_to receive(:log_exception)

          expect(service.generate_tokens).to eq({})
        end

        it 'does not attempt the SigNoz exchange' do
          expect(Gitlab::HTTP).not_to receive(:post)

          service.generate_tokens
        end

        it_behaves_like 'a recorded mint', outcome: 'unexpected_role', role: nil
      end
    end

    context 'when the SigNoz exchange returns a non-200' do
      let(:error_response) { instance_double(HTTParty::Response, code: 403, body: 'forbidden') }

      before do
        allow(Gitlab::HTTP).to receive(:post).and_return(error_response)
      end

      it 'returns an empty hash' do
        expect(service.generate_tokens).to eq({})
      end

      it_behaves_like 'a recorded mint', outcome: 'upstream_rejected', role: 'ADMIN', upstream_status: 403
    end

    context 'when the SigNoz response is missing tokens' do
      let(:empty_response) do
        instance_double(HTTParty::Response, code: 200, body: Gitlab::Json.dump({ 'data' => {} }))
      end

      before do
        allow(Gitlab::HTTP).to receive(:post).and_return(empty_response)
      end

      it 'returns an empty hash' do
        expect(service.generate_tokens).to eq({})
      end

      it_behaves_like 'a recorded mint', outcome: 'authentication_error', role: 'ADMIN', upstream_status: 200
    end

    context 'when the SigNoz response body is malformed JSON' do
      let(:malformed_response) do
        instance_double(HTTParty::Response, code: 200, body: '{"data": {"accessToken": }')
      end

      before do
        allow(Gitlab::HTTP).to receive(:post).and_return(malformed_response)
      end

      it 'logs an AuthenticationError and returns an empty hash' do
        expect(Gitlab::ErrorTracking).to receive(:log_exception)
          .with(instance_of(described_class::AuthenticationError))

        expect(service.generate_tokens).to eq({})
      end

      it_behaves_like 'a recorded mint', outcome: 'authentication_error', role: 'ADMIN', upstream_status: 200
    end

    context 'when the SigNoz response body is JSON but not an object' do
      where(:body) { ['[]', '"ok"'] }

      with_them do
        before do
          allow(Gitlab::HTTP).to receive(:post).and_return(instance_double(HTTParty::Response, code: 200, body: body))
        end

        it 'records an unexpected_error mint and re-raises', :aggregate_failures do
          expect { service.generate_tokens }.to raise_error(StandardError)

          expect(Gitlab::AuthLogger).to have_received(:info).once.with(
            hash_including(outcome: 'unexpected_error', o11y_role: 'ADMIN', Labkit::Fields::HTTP_STATUS_CODE => 200)
          )
          expect(mint_counter).to have_received(:increment).once.with({ outcome: 'unexpected_error', role: 'ADMIN' })
        end
      end
    end

    context 'when the HTTP call raises' do
      before do
        allow(Gitlab::HTTP).to receive(:post).and_raise(SocketError.new('boom'))
      end

      it 'logs and returns an empty hash' do
        expect(Gitlab::ErrorTracking).to receive(:log_exception)
          .with(instance_of(described_class::NetworkError))

        expect(service.generate_tokens).to eq({})
      end

      it_behaves_like 'a recorded mint', outcome: 'network_error', role: 'ADMIN'
    end

    context 'when configuration is incomplete' do
      before do
        allow(o11y_settings).to receive(:o11y_service_url).and_return(nil)
      end

      it 'logs and returns an empty hash' do
        expect(Gitlab::ErrorTracking).to receive(:log_exception)
          .with(instance_of(described_class::ConfigurationError))

        expect(service.generate_tokens).to eq({})
      end
    end

    context 'when the SigNoz OAuth application is not configured' do
      before do
        allow(Gitlab::CurrentSettings).to receive(:o11y_oauth_application).and_return(nil)
      end

      it 'logs and returns an empty hash without calling SigNoz' do
        expect(Gitlab::ErrorTracking).to receive(:log_exception)
          .with(instance_of(described_class::ConfigurationError))
        expect(Gitlab::HTTP).not_to receive(:post)

        expect(service.generate_tokens).to eq({})
      end

      it_behaves_like 'a recorded mint', outcome: 'configuration_error', role: nil
    end

    context 'when o11y_service_url is not a valid HTTPS URL' do
      # blank is already covered by the "configuration is incomplete" context above
      where(:invalid_url) do
        ['http://o11y.example.com', 'not-a-url', 'ftp://o11y.example.com']
      end

      with_them do
        before do
          allow(o11y_settings).to receive(:o11y_service_url).and_return(invalid_url)
        end

        it 'logs a ConfigurationError and returns an empty hash' do
          expect(Gitlab::ErrorTracking).to receive(:log_exception)
            .with(instance_of(described_class::ConfigurationError))

          expect(service.generate_tokens).to eq({})
        end

        it 'does not attempt the SigNoz exchange' do
          expect(Gitlab::HTTP).not_to receive(:post)

          service.generate_tokens
        end
      end
    end

    context 'when a required input is missing' do
      shared_examples 'a configuration_error mint without' do |*omitted_fields|
        it 'records the mint without the missing fields', :aggregate_failures do
          expect(service.generate_tokens).to eq({})

          expect(Gitlab::AuthLogger).to have_received(:info).once do |payload|
            expect(payload).to include(outcome: 'configuration_error')
            expect(payload.keys).not_to include(*omitted_fields)
          end
          expect(mint_counter).to have_received(:increment).once.with({ outcome: 'configuration_error', role: 'none' })
        end
      end

      context 'when o11y_settings is nil' do
        let(:o11y_settings) { nil }

        it_behaves_like 'a configuration_error mint without', Labkit::Fields::GL_NAMESPACE_ID, :o11y_host
      end

      context 'when user is nil' do
        let(:user) { nil }

        it_behaves_like 'a configuration_error mint without', Labkit::Fields::GL_USER_ID
      end

      context 'when the setting has no group' do
        before do
          allow(o11y_settings).to receive(:group).and_return(nil)
        end

        it_behaves_like 'a configuration_error mint without', Labkit::Fields::GL_NAMESPACE_ID
      end

      context 'when access_resource is nil' do
        let(:access_resource) { nil }

        it_behaves_like 'a configuration_error mint without', :access_resource_type, :access_resource_id
      end

      context 'when o11y_service_url cannot be parsed' do
        before do
          allow(o11y_settings).to receive(:o11y_service_url).and_return('https://o11y exa mple.com')
        end

        it_behaves_like 'a configuration_error mint without', :o11y_host
      end
    end

    describe '#mint_gitlab_assertion' do
      # Exercises the real Doorkeeper/OIDC signing path (not stubbed) to
      # verify role and instance are bound inside the signed id_token rather
      # than left to an unsigned request field -- see
      # https://gitlab.com/gitlab-org/embody-team/experimental-observability/documentation/-/work_items/159
      subject(:service) { described_class.new(o11y_settings: o11y_settings, user: owner, access_resource: group) }

      before do
        # Unstub the minting seam for this context only.
        allow(service).to receive(:mint_gitlab_assertion).and_call_original
        allow(Gitlab::HTTP).to receive(:post).and_return(success_response)
      end

      def decoded_claims(id_token)
        public_key = Doorkeeper::OpenidConnect.signing_key.public_key
        JWT.decode(id_token, public_key, true, algorithm: Doorkeeper::OpenidConnect.signing_algorithm.to_s).first
      end

      it 'signs the resolved role into the id_token as a custom claim' do
        assertion = service.send(:mint_gitlab_assertion, 'ADMIN')

        claims = decoded_claims(assertion[:id_token])
        expect(claims['https://gitlab.org/claims/o11y/role']).to eq('ADMIN')
      end

      it 'signs the instance (o11y_service_url) into the id_token as a custom claim' do
        assertion = service.send(:mint_gitlab_assertion, 'EDITOR')

        claims = decoded_claims(assertion[:id_token])
        expect(claims['https://gitlab.org/claims/o11y/instance']).to eq('https://o11y.example.com')
      end

      it 'signs a unique jti claim into the id_token' do
        # jti lets SigNoz reject a replayed token (documentation#160 Tier 0)
        # -- verify it's present and that two separate mints never collide.
        first = decoded_claims(service.send(:mint_gitlab_assertion, 'EDITOR')[:id_token])
        second = decoded_claims(service.send(:mint_gitlab_assertion, 'EDITOR')[:id_token])

        expect(first['jti']).to be_present
        expect(second['jti']).to be_present
        expect(first['jti']).not_to eq(second['jti'])
      end

      it 'signs a short expiry into the id_token, distinct from the default OIDC id_token TTL' do
        # The BFF exchange is a single synchronous request/response, so the
        # token only needs to survive that round trip -- see
        # Observability::O11yBffSession::BFF_TOKEN_TTL.
        assertion = service.send(:mint_gitlab_assertion, 'EDITOR')

        claims = decoded_claims(assertion[:id_token])
        expect(claims['exp'] - claims['iat']).to eq(Observability::O11yBffSession::BFF_TOKEN_TTL.to_i)
      end

      it 'revokes the minted access token after use' do
        service.send(:mint_gitlab_assertion, 'EDITOR')

        expect(Doorkeeper::AccessToken.last).to be_revoked
      end

      it 'logs and does not raise when revoking the access token fails' do
        allow_next_instance_of(Doorkeeper::AccessToken) do |token|
          allow(token).to receive(:revoke).and_raise(ActiveRecord::StatementInvalid.new('db down'))
        end

        expect(Gitlab::ErrorTracking).to receive(:log_exception)
          .with(instance_of(ActiveRecord::StatementInvalid), user_id: owner.id)

        expect { service.send(:mint_gitlab_assertion, 'EDITOR') }.not_to raise_error
      end

      it 'produces a token that fails signature verification if role is tampered with post-signing' do
        assertion = service.send(:mint_gitlab_assertion, 'EDITOR')
        header, payload, signature = assertion[:id_token].split('.')

        tampered_payload = Base64.urlsafe_encode64(
          Gitlab::Json::SafeParser.parse(Base64.urlsafe_decode64(payload)).merge(
            'https://gitlab.org/claims/o11y/role' => 'ADMIN'
          ).to_json,
          padding: false
        )
        tampered_token = [header, tampered_payload, signature].join('.')

        expect { decoded_claims(tampered_token) }.to raise_error(JWT::VerificationError)
      end
    end

    context 'when handling the mTLS client certificate' do
      let(:cert_path) { Tempfile.new('bff-cert').path }
      let(:key_path) { Tempfile.new('bff-key').path }
      let(:cert_pem) { File.read(Rails.root.join('spec/fixtures/x509_certificate.crt')) }
      let(:key_pem) { File.read(Rails.root.join('spec/fixtures/x509_certificate_pk.key')) }

      after do
        FileUtils.rm_f(cert_path)
        FileUtils.rm_f(key_path)
      end

      def stub_mtls_config(enabled:, port:, cert:)
        stub_config(observability: {
          bff_mtls: {
            enabled: enabled,
            certificate_file: cert ? cert_path : nil,
            private_key_file: cert ? key_path : nil,
            listener_port: port ? 8443 : nil
          }
        })
      end

      before do
        File.write(cert_path, cert_pem)
        File.write(key_path, key_pem)
        allow(Gitlab::HTTP).to receive(:post).and_return(success_response)
      end

      context 'when mTLS is enabled and fully configured' do
        where(:service_url, :expected_url) do
          'https://o11y.example.com'       | 'https://o11y.example.com:8443/api/v1/complete/gitlab/bff'
          'https://other.o11y.example.com' | 'https://other.o11y.example.com:8443/api/v1/complete/gitlab/bff'
        end

        with_them do
          before do
            stub_mtls_config(enabled: true, port: true, cert: true)
            allow(o11y_settings).to receive(:o11y_service_url).and_return(service_url)
          end

          it 'targets the listener port on the tenant host and presents the client cert' do
            expect(Gitlab::HTTP).to receive(:post)
              .with(expected_url, hash_including(pem: "#{cert_pem}\n#{key_pem}"))
              .and_return(success_response)

            service.generate_tokens
          end
        end
      end

      context 'when mTLS is disabled' do
        before do
          stub_mtls_config(enabled: false, port: false, cert: false)
        end

        it 'falls back to o11y_service_url with no client cert' do
          expect(Gitlab::HTTP).to receive(:post)
            .with('https://o11y.example.com/api/v1/complete/gitlab/bff', hash_not_including(:pem))
            .and_return(success_response)

          service.generate_tokens
        end
      end

      context 'when mTLS is enabled but incompletely configured' do
        where(:port, :cert) do
          true  | false
          false | true
          false | false
        end

        with_them do
          before do
            stub_mtls_config(enabled: true, port: port, cert: cert)
          end

          it 'fails closed: logs a ConfigurationError and returns an empty hash without calling SigNoz' do
            expect(Gitlab::ErrorTracking).to receive(:log_exception)
              .with(instance_of(described_class::ConfigurationError))
            expect(Gitlab::HTTP).not_to receive(:post)

            expect(service.generate_tokens).to eq({})
          end
        end
      end

      context 'when a cert file disappears between the existence check and the read' do
        before do
          stub_mtls_config(enabled: true, port: true, cert: true)
          allow(File).to receive(:read).and_call_original
          allow(File).to receive(:read).with(cert_path).and_raise(Errno::ENOENT, cert_path)
        end

        it 'logs a ConfigurationError and returns an empty hash' do
          expect(Gitlab::ErrorTracking).to receive(:log_exception)
            .with(instance_of(described_class::ConfigurationError))

          expect(service.generate_tokens).to eq({})
        end
      end

      context 'when the client cert files are unusable' do
        where(:bad_path, :content) do
          :cert_path | "not-a-pem\n"
          :key_path  | "not-a-pem\n"
          :key_path  | lazy { OpenSSL::PKey::RSA.new(2048).to_pem }
          :key_path  | lazy { OpenSSL::X509::Certificate.new(cert_pem).public_key.to_pem }
        end

        with_them do
          before do
            stub_mtls_config(enabled: true, port: true, cert: true)
            File.write(public_send(bad_path), content)
          end

          it 'logs a ConfigurationError without calling SigNoz' do
            expect(Gitlab::ErrorTracking).to receive(:log_exception)
              .with(instance_of(described_class::ConfigurationError))
            expect(Gitlab::HTTP).not_to receive(:post)

            expect(service.generate_tokens).to eq({})
          end

          it_behaves_like 'a recorded mint', outcome: 'configuration_error', role: 'ADMIN'
        end
      end
    end
  end
end
