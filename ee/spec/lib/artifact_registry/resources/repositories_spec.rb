# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::Resources::Repositories, :aggregate_failures, feature_category: :artifact_registry do
  using RSpec::Parameterized::TableSyntax

  include_context 'with an Artifact Registry resource'

  let(:repository_response) do
    {
      'id' => 'a1b2c3d4-0000-0000-0000-000000000000',
      'name' => name,
      'format' => 'maven',
      'kind' => 'hosted',
      'visibility' => 'private',
      'description' => 'A hosted Maven repository',
      'artifacts_count' => 12,
      'downloads_count' => 340,
      'size_bytes' => 987_654,
      'created_at' => '2026-07-01T10:00:00Z',
      'last_updated_at' => '2026-07-02T11:30:00Z',
      'created_by' => '101',
      'updated_by' => '202'
    }
  end

  describe '#repository_statistics' do
    let(:format) { 'maven' }
    let(:http_method) { :get }
    let(:request_url) { "#{repository_url}/statistics" }

    let(:stored_counters) { { 'artifacts_count' => 3, 'size_bytes' => 987_654, 'downloads_count' => 11 } }
    let(:maven_statistics) do
      stored_counters.merge('packages_count' => 1, 'versions_count' => 2, 'files_count' => 6)
    end

    let(:npm_statistics) do
      stored_counters.merge('packages_count' => 4, 'versions_count' => 8, 'files_count' => 10,
        'dist_tags_count' => 12)
    end

    let(:container_statistics) do
      stored_counters.merge('images_count' => 5, 'tags_count' => 7, 'manifests_count' => 9)
    end

    let(:statistics_response) { maven_statistics }

    def perform
      client.repository_statistics(slug: slug, repository_name: name, format: format)
    end

    it 'reads the repository statistics path with no query and no format segment', :aggregate_failures do
      request = stub_request(:get, request_url)
        .to_return(status: 200, body: statistics_response.to_json, headers: json_headers)

      perform

      expect(request).to have_been_requested.once
      expect(a_request(:get, request_url).with { |req| req.uri.query.blank? }).to have_been_made
      expect(a_request(:get, %r{/#{format}/})).not_to have_been_made
    end

    context 'with each format branch of the response' do
      where(:format, :branch, :reader, :count, :other_reader) do
        'maven'  | :maven_statistics     | :packages_count | 1 | :images_count
        'npm'    | :npm_statistics       | :packages_count | 4 | :images_count
        'docker' | :container_statistics | :images_count   | 5 | :packages_count
        'oci'    | :container_statistics | :images_count   | 5 | :packages_count
      end

      with_them do
        it 'returns a RepositoryStatistics with the family count and nil for the other', :aggregate_failures do
          stub_request(:get, request_url)
            .to_return(status: 200, body: public_send(branch).to_json, headers: json_headers)

          result = perform

          expect(result).to be_a(ArtifactRegistry::RepositoryStatistics)
          expect(result.public_send(reader)).to eq(count)
          expect(result.public_send(other_reader)).to be_nil
        end
      end
    end

    context 'when the hosted repository holds nothing' do
      where(:format, :branch, :reader) do
        'maven'  | :maven_statistics     | :packages_count
        'docker' | :container_statistics | :images_count
      end

      with_them do
        it 'reads the zero count as a count rather than an absence' do
          body = public_send(branch).merge(reader.to_s => 0)
          stub_request(:get, request_url).to_return(status: 200, body: body.to_json, headers: json_headers)

          expect(perform.public_send(reader)).to eq(0)
        end
      end
    end

    context 'when AR answers 404' do
      where(:body) do
        [
          '{"error":{"code":"not_found"}}',
          '',
          'not json'
        ]
      end

      with_them do
        it 'returns nil and reports nothing to error tracking', :aggregate_failures do
          allow(Gitlab::ErrorTracking).to receive(:log_exception)
          stub_request(:get, request_url).to_return(status: 404, body: body, headers: json_headers)

          expect(perform).to be_nil
          expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
        end
      end
    end

    context 'when AR answers 401, 403, or a 4xx other than 404' do
      where(:status, :error_class, :log_count) do
        401 | described_class::AuthorizationError | 1
        403 | described_class::AuthorizationError | 1
        400 | described_class::ApiError           | 0
        409 | described_class::ApiError           | 0
        422 | described_class::ApiError           | 0
      end

      with_them do
        it 'raises the mapped exception preserving request_id and status, reporting only a 401 or 403',
          :aggregate_failures do
          allow(Gitlab::ErrorTracking).to receive(:log_exception)
          stub_request(:get, request_url).to_return(
            status: status, body: error_envelope(request_id: 'req-stats-id').to_json, headers: json_headers
          )

          expect { perform }.to raise_error(error_class) do |error|
            expect(error.status).to eq(status)
            expect(error.request_id).to eq('req-stats-id')
          end
          expect(Gitlab::ErrorTracking).to have_received(:log_exception).exactly(log_count).times
          expect(Gitlab::ErrorTracking).to have_received(:log_exception)
            .with(instance_of(error_class), hash_including(status: status, request_id: 'req-stats-id'))
            .exactly(log_count).times
        end
      end
    end

    context 'when AR answers 429 or a 5xx' do
      where(:status) { [429, 500, 501, 502, 503] }

      with_them do
        it 'raises UnavailableError preserving request_id and status, with one error-tracking delivery carrying both',
          :aggregate_failures do
          allow(Gitlab::ErrorTracking).to receive(:log_exception)
          stub_request(:get, request_url).to_return(
            status: status, body: error_envelope(request_id: 'req-stats-id').to_json, headers: json_headers
          )

          expect { perform }.to raise_error(described_class::UnavailableError) do |error|
            expect(error.status).to eq(status)
            expect(error.request_id).to eq('req-stats-id')
          end
          expect(Gitlab::ErrorTracking).to have_received(:log_exception).once.with(
            instance_of(described_class::UnavailableError),
            hash_including(status: status, request_id: 'req-stats-id')
          )
        end
      end
    end

    context 'when AR answers a 500 whose body fails JSON parsing' do
      it 'raises UnavailableError keeping the status, with one error-tracking delivery carrying it',
        :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_request(:get, request_url).to_return(status: 500, body: 'not json', headers: json_headers)

        expect { perform }.to raise_error(described_class::UnavailableError, /unreadable response/) do |error|
          expect(error.status).to eq(500)
        end
        expect(Gitlab::ErrorTracking).to have_received(:log_exception).once.with(
          instance_of(described_class::UnavailableError), hash_including(status: 500)
        )
      end
    end

    context 'when a timeout or connection failure occurs on the GET' do
      let(:timeout) { ->(stub) { stub.to_timeout } }
      let(:connection_failure) { ->(stub) { stub.to_raise(Faraday::ConnectionFailed) } }

      where(:failure, :fail_request) do
        'a timeout'            | ref(:timeout)
        'a connection failure' | ref(:connection_failure)
      end

      with_them do
        it 'retries once, raises UnavailableError, and logs each attempt plus the terminal failure',
          :aggregate_failures do
          logged = []
          allow(Gitlab::ErrorTracking).to receive(:log_exception) { |*args| logged << args }
          stub_const('ArtifactRegistry::Transport::RETRY_OPTIONS', retry_options)
          fail_request.call(stub_request(:get, request_url))

          expect { perform }.to raise_error(described_class::UnavailableError)
          expect(a_request(:get, request_url)).to have_been_made.times(retry_options[:max] + 1)
          expect(Gitlab::ErrorTracking).to have_received(:log_exception).exactly(retry_options[:max] + 2).times
          expect(logged.to_s).not_to include(token)
        end
      end
    end

    context 'when the GET fails with a TLS error' do
      it 'raises UnavailableError without retrying, logging the one attempt plus the terminal failure',
        :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_request(:get, request_url).to_raise(Faraday::SSLError.new('certificate verify failed'))

        expect { perform }.to raise_error(
          described_class::UnavailableError, /TLS connection failed.*certificate verify failed/
        )
        expect(a_request(:get, request_url)).to have_been_made.once
        expect(Gitlab::ErrorTracking).to have_received(:log_exception).twice
      end
    end

    context 'when handling the credential' do
      let(:service_credential) { instance_double(ArtifactRegistry::ServiceCredential, token: 'svc') }

      it 'sends the per-user token as a Bearer header and no service-token header, never in the URI',
        :aggregate_failures do
        stub_request(:get, request_url)
          .to_return(status: 200, body: statistics_response.to_json, headers: json_headers)

        perform

        expect(token_exchange).to have_received(:token_for).with(current_user, nil)
        expect(a_request(:get, request_url).with(headers: { 'Authorization' => "Bearer #{token}" }))
          .to have_been_made
        expect(
          a_request(:get, request_url)
            .with { |req| req.headers.key?(ArtifactRegistry::Transport::SERVICE_TOKEN_HEADER) }
        ).not_to have_been_made
        expect(a_request(:get, request_url).with { |req| req.uri.to_s.exclude?(token) }).to have_been_made
        expect(service_credential).not_to have_received(:token)
      end
    end

    context 'when AR answers 200 without the count the format family requires' do
      context 'with a maven read' do
        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{}',
          body_class: 'Hash', label: 'maven, no count'
        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{"images_count":5}',
          body_class: 'Hash', label: 'maven, only images_count'
      end

      context 'with an npm read' do
        let(:format) { 'npm' }

        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{"images_count":5}',
          body_class: 'Hash', label: 'npm, only images_count'
      end

      context 'with a docker read' do
        let(:format) { 'docker' }

        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{}',
          body_class: 'Hash', label: 'docker, no count'
        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{"packages_count":1}',
          body_class: 'Hash', label: 'docker, only packages_count'
      end

      context 'with an oci read' do
        let(:format) { 'oci' }

        it_behaves_like 'rejecting an unexpected success body', status: 200, body: '{"packages_count":1}',
          body_class: 'Hash', label: 'oci, only packages_count'
      end
    end

    context 'when AR answers 200 with the family count present but null' do
      where(:format, :body, :reader) do
        'maven'  | '{"packages_count":null}' | :packages_count
        'npm'    | '{"packages_count":null}' | :packages_count
        'docker' | '{"images_count":null}'   | :images_count
        'oci'    | '{"images_count":null}'   | :images_count
      end

      with_them do
        it 'returns the value object with a null count rather than refusing the body', :aggregate_failures do
          stub_request(:get, request_url).to_return(status: 200, body: body, headers: json_headers)

          result = perform

          expect(result).to be_a(ArtifactRegistry::RepositoryStatistics)
          expect(result.public_send(reader)).to be_nil
        end
      end
    end

    context 'when AR returns a success response the contract does not allow' do
      it_behaves_like 'rejecting an unexpected success body', status: 200, body: '["oops"]', body_class: 'Array'
      it_behaves_like 'rejecting an unexpected success body', status: 204, body: '', body_class: 'NilClass'
    end

    context 'when slug or the repository name is blank or a bare dot-segment' do
      where(:slug, :name) do
        ''         | 'my-repo'
        '..'       | 'my-repo'
        'my-group' | ''
        'my-group' | '..'
      end

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          request = stub_request(:get, %r{#{Regexp.escape(base_url)}}).to_return(
            status: 200, body: statistics_response.to_json, headers: json_headers
          )

          expect { perform }.to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end
    end

    context 'when the format is not one Artifact Registry serves' do
      where(:format) { [nil, '', 'helm', 'not-a-format'] }

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          request = stub_request(:get, %r{#{Regexp.escape(base_url)}}).to_return(
            status: 200, body: statistics_response.to_json, headers: json_headers
          )

          expect { perform }.to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
          expect(request).not_to have_been_requested
        end
      end
    end

    context 'when the slug and repository name contain path separators' do
      let(:slug) { 'grp/x' }
      let(:name) { 'evil/segment' }

      it 'percent-encodes each path segment so a value cannot smuggle extra path segments', :aggregate_failures do
        encoded = stub_request(:get, "#{base_url}/api/v1/grp%2Fx/repositories/evil%2Fsegment/statistics")
          .to_return(status: 200, body: statistics_response.to_json, headers: json_headers)
        traversed = stub_request(:get, "#{base_url}/api/v1/grp/x/repositories/evil/segment/statistics")

        perform

        expect(encoded).to have_been_requested
        expect(traversed).not_to have_been_requested
      end
    end
  end

  describe '#update_repository' do
    let(:perform) { client.update_repository(slug: slug, name: name, visibility: 'public') }
    let(:http_method) { :patch }
    let(:request_url) { repository_url }

    context 'when AR returns 200 with the updated repository' do
      it 'PATCHes only the mutable fields, attaches the Bearer credential, and returns the updated Repository',
        :aggregate_failures do
        request = stub_request(:patch, repository_url)
          .with(
            body: { visibility: 'public', description: 'Now public' },
            headers: { 'Authorization' => "Bearer #{token}" }
          )
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        result = client.update_repository(slug: slug, name: name, visibility: 'public', description: 'Now public')

        expect(result).to be_a(ArtifactRegistry::Repository)
        expect(request).to have_been_requested
      end

      it 'sends only the mutable fields the caller provided' do
        request = stub_request(:patch, repository_url)
          .with(body: { visibility: 'public' })
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, visibility: 'public')

        expect(request).to have_been_requested
      end

      it 'sends an explicit nil description as JSON null rather than omitting it' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"description":null}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, description: nil)

        expect(request).to have_been_requested
      end
    end

    context 'when the caller supplies remote settings' do
      it 'sends the settings object as the only field, so settings alone is a complete update' do
        settings = { url: 'https://upstream.example.test', cache_validity_hours: 24 }
        request = stub_request(:patch, repository_url)
          .with(body: { settings: settings })
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, settings: settings)

        expect(request).to have_been_requested
      end

      it 'sends the settings object beside the common fields' do
        request = stub_request(:patch, repository_url)
          .with(body: { visibility: 'public', settings: { url: 'https://upstream.example.test' } })
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, visibility: 'public',
          settings: { url: 'https://upstream.example.test' })

        expect(request).to have_been_requested
      end

      it 'omits the credentials key the settings object carries none of, leaving the stored values alone' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"settings":{"cache_validity_hours":24}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, settings: { cache_validity_hours: 24 })

        expect(request).to have_been_requested
      end

      it 'sends a credentials object the settings object carries, replacing the stored values' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"settings":{"credentials":{"auth_token":"upstream-token"}}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, settings: { credentials: { auth_token: 'upstream-token' } })

        expect(request).to have_been_requested
      end

      it 'sends an explicit nil credentials as JSON null, which clears the stored values' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"settings":{"credentials":null}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, settings: { credentials: nil })

        expect(request).to have_been_requested
      end

      it 'refuses an explicit nil settings, which AR rejects, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect { client.update_repository(slug: slug, name: name, settings: nil) }
          .to raise_error(ArgumentError, /settings must not be nil/)
        expect(token_exchange).not_to have_received(:token_for)
        expect(request).not_to have_been_requested
      end

      it 'sends an empty settings object rather than reading it as no field at all' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"settings":{}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, settings: {})

        expect(request).to have_been_requested
      end
    end

    context 'when the caller supplies rpm settings' do
      it 'sends the signing key ids as the settings, beside the common fields' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"description":"rotated","settings":{"signing_key_id":"key-b","secondary_signing_key_id":null}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, description: 'rotated',
          rpm_settings: { signing_key_id: 'key-b', secondary_signing_key_id: nil })

        expect(request).to have_been_requested
      end

      it 'refuses an explicit nil, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect { client.update_repository(slug: slug, name: name, rpm_settings: nil) }
          .to raise_error(ArgumentError, 'rpm_settings must not be nil')
        expect(request).not_to have_been_requested
      end

      it 'refuses settings beside them, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect do
          client.update_repository(slug: slug, name: name, settings: { url: 'https://upstream.example.test' },
            rpm_settings: { signing_key_id: 'key-b' })
        end.to raise_error(ArgumentError, 'settings, rpm_settings and debian_settings are mutually exclusive')
        expect(request).not_to have_been_requested
      end
    end

    context 'when the caller supplies debian settings' do
      it 'sends the signing key ids as the settings, beside the common fields' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"description":"rotated","settings":{"signing_key_id":"key-b","secondary_signing_key_id":null}}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, description: 'rotated',
          debian_settings: { signing_key_id: 'key-b', secondary_signing_key_id: nil })

        expect(request).to have_been_requested
      end

      it 'refuses an explicit nil, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect { client.update_repository(slug: slug, name: name, debian_settings: nil) }
          .to raise_error(ArgumentError, 'debian_settings must not be nil')
        expect(request).not_to have_been_requested
      end

      it 'refuses rpm settings beside them, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect do
          client.update_repository(slug: slug, name: name, rpm_settings: { signing_key_id: 'key-b' },
            debian_settings: { signing_key_id: 'key-b' })
        end.to raise_error(ArgumentError, 'settings, rpm_settings and debian_settings are mutually exclusive')
        expect(request).not_to have_been_requested
      end

      it 'refuses settings beside them, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect do
          client.update_repository(slug: slug, name: name, settings: { url: 'https://upstream.example.test' },
            debian_settings: { signing_key_id: 'key-b' })
        end.to raise_error(ArgumentError, 'settings, rpm_settings and debian_settings are mutually exclusive')
        expect(request).not_to have_been_requested
      end
    end

    context 'when the caller supplies an upstream list' do
      let(:update_with_list) do
        client.update_repository(slug: slug, name: name,
          upstream_repository_ids: %w[01928f3a-7b2c-7d4e-8f5a-000000000001])
      end

      it 'sends the ids as the only field, in the order given' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"upstream_repository_ids":["01928f3a-7b2c-7d4e-8f5a-000000000002",' \
                  '"01928f3a-7b2c-7d4e-8f5a-000000000001"]}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name,
          upstream_repository_ids: %w[01928f3a-7b2c-7d4e-8f5a-000000000002 01928f3a-7b2c-7d4e-8f5a-000000000001])

        expect(request).to have_been_requested
      end

      it 'sends the list beside the common fields' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"description":"Now virtual","upstream_repository_ids":' \
                  '["01928f3a-7b2c-7d4e-8f5a-000000000001"]}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, description: 'Now virtual',
          upstream_repository_ids: %w[01928f3a-7b2c-7d4e-8f5a-000000000001])

        expect(request).to have_been_requested
      end

      it 'sends an empty list as an empty array, which dissociates every upstream' do
        request = stub_request(:patch, repository_url)
          .with(body: '{"upstream_repository_ids":[]}')
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)

        client.update_repository(slug: slug, name: name, upstream_repository_ids: [])

        expect(request).to have_been_requested
      end

      it 'refuses an explicit nil list, which AR rejects, without contacting AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect { client.update_repository(slug: slug, name: name, upstream_repository_ids: nil) }
          .to raise_error(ArgumentError, 'upstream_repository_ids must not be nil')
        expect(token_exchange).not_to have_received(:token_for)
        expect(request).not_to have_been_requested
      end

      it 'raises ApiError carrying the upstream id AR refused', :aggregate_failures do
        stub_ar_patch(
          status: 422,
          body: error_envelope(code: 'unprocessable_entity', message: 'upstream repository is not eligible')
            .deep_merge(error: { details: { upstream_repository_id: '01928f3a-7b2c-7d4e-8f5a-000000000001' } })
            .to_json
        )

        expect { update_with_list }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(422)
          expect(error.details).to eq({ 'upstream_repository_id' => '01928f3a-7b2c-7d4e-8f5a-000000000001' })
        end
      end

      it 'raises ApiError when AR refuses the list on a repository that is not virtual', :aggregate_failures do
        stub_ar_patch(status: 400,
          body: error_envelope(code: 'bad_request', message: 'not a virtual repository').to_json)

        expect { update_with_list }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(400)
          expect(error.details).to be_nil
        end
      end
    end

    context 'when the caller provides no mutable field' do
      it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
        request = stub_request(:patch, repository_url)

        expect { client.update_repository(slug: slug, name: name) }
          .to raise_error(ArgumentError, /at least one mutable field is required/)
        expect(token_exchange).not_to have_received(:token_for)
        expect(request).not_to have_been_requested
      end
    end

    context 'when AR returns a success response the contract does not allow' do
      it_behaves_like 'rejecting an unexpected success body', status: 204, body: '', body_class: 'NilClass'
      it_behaves_like 'rejecting an unexpected success body', status: 200, body: '"nope"', body_class: 'String'
    end

    context 'when the name contains path traversal characters' do
      let(:name) { '../evil' }

      it 'percent-encodes the name segment so it cannot traverse', :aggregate_failures do
        encoded = stub_request(:patch, "#{base_url}/api/v1/#{slug}/repositories/..%2Fevil")
          .to_return(status: 200, body: repository_response.to_json, headers: json_headers)
        traversed = stub_request(:patch, "#{base_url}/api/v1/#{slug}/evil")

        client.update_repository(slug: slug, name: name, visibility: 'public')

        expect(encoded).to have_been_requested
        expect(traversed).not_to have_been_requested
      end
    end

    context 'when slug or name is blank or a bare dot-segment' do
      where(:slug, :name) do
        ''         | 'my-repo'
        '..'       | 'my-repo'
        'my-group' | ''
        'my-group' | '..'
      end

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          expect { client.update_repository(slug: slug, name: name, visibility: 'public') }
            .to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
        end
      end
    end

    context 'when AR returns 404' do
      it 'raises ApiError (a genuine not-found), unlike the idempotent delete', :aggregate_failures do
        stub_ar_patch(status: 404, body: error_envelope(code: 'not_found', request_id: 'req-404').to_json)

        expect { client.update_repository(slug: slug, name: name, visibility: 'public') }
          .to raise_error(described_class::ApiError) do |error|
            expect(error.status).to eq(404)
            expect(error.request_id).to eq('req-404')
          end
      end
    end

    context 'when AR returns a mutation validation error' do
      it 'raises ApiError carrying the envelope', :aggregate_failures do
        stub_ar_patch(status: 422, body: error_envelope(code: 'unprocessable', message: 'invalid update').to_json)

        expect { client.update_repository(slug: slug, name: name, description: 'x') }
          .to raise_error(described_class::ApiError) do |error|
            expect(error.status).to eq(422)
            expect(error.message).to include('invalid update')
          end
      end
    end

    context 'when a transport failure occurs on the PATCH' do
      it 'does not retry and issues the PATCH exactly once', :aggregate_failures do
        stub_request(:patch, repository_url).to_timeout

        expect { client.update_repository(slug: slug, name: name, visibility: 'public') }
          .to raise_error(described_class::UnavailableError)
        expect(a_request(:patch, repository_url)).to have_been_made.once
      end
    end
  end

  describe '#delete_repository' do
    subject(:result) { client.delete_repository(slug: slug, name: name) }

    context 'when AR returns 204' do
      it 'issues a destructive DELETE with the Bearer credential and returns true', :aggregate_failures do
        request = stub_request(:delete, repository_url)
          .with(headers: { 'Authorization' => "Bearer #{token}" }, query: { destructive: 'true' })
          .to_return(status: 204, body: '', headers: json_headers)

        expect(result).to be(true)
        expect(request).to have_been_requested
      end
    end

    context 'when AR returns 202 because the repository still held artifacts' do
      it 'returns true' do
        stub_ar_delete(status: 202)

        expect(result).to be(true)
      end
    end

    context 'when AR answers another 2xx' do
      it 'raises UnavailableError rather than reading it as a delete' do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_delete(status: 200, body: '{}')

        expect { result }.to raise_error(described_class::UnavailableError, /unexpected success response/)
      end
    end

    context 'when AR returns 404 (idempotent delete)' do
      it 'returns false without a report when the envelope confirms the not-found', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_delete(status: 404, body: error_envelope(code: 'not_found').to_json)

        expect(result).to be(false)
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end

      it 'raises ApiError when the 404 body is empty', :aggregate_failures do
        stub_ar_delete(status: 404, body: '')

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(404)
          expect(error.code).to be_nil
        end
      end

      it 'raises ApiError when an intermediary returns an HTML 404 with no error envelope' do
        stub_request(:delete, repository_url)
          .with(query: { destructive: 'true' })
          .to_return(status: 404, body: '<html>404 Not Found</html>', headers: { 'Content-Type' => 'text/html' })

        expect { result }.to raise_error(described_class::ApiError)
      end
    end

    context 'when AR returns 409' do
      it 'raises ApiError without a report rather than treating it as a successful delete', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_delete(status: 409, body: error_envelope(code: 'conflict', message: 'not empty').to_json)

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(409)
          expect(error.message).to include('not empty')
        end
        expect(Gitlab::ErrorTracking).not_to have_received(:log_exception)
      end
    end

    context 'when AR returns 400 because the delete contract no longer accepts the request' do
      it 'reports the rejection to error tracking and raises ApiError', :aggregate_failures do
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
        stub_ar_delete(
          status: 400,
          body: error_envelope(code: 'bad_request', message: 'destructive is required', request_id: 'req-400').to_json
        )

        expect { result }.to raise_error(described_class::ApiError) do |error|
          expect(error.status).to eq(400)
          expect(error.code).to eq('bad_request')
        end
        expect(Gitlab::ErrorTracking).to have_received(:log_exception).with(
          instance_of(described_class::ApiError),
          hash_including(url: base_url, method: :delete, status: 400, code: 'bad_request', request_id: 'req-400',
            slug: slug)
        )
      end
    end

    context 'when the name contains a path separator' do
      let(:name) { 'evil/segment' }

      it 'percent-encodes the name segment so it cannot smuggle extra path segments', :aggregate_failures do
        encoded = stub_request(:delete, "#{base_url}/api/v1/#{slug}/repositories/evil%2Fsegment")
          .with(query: { destructive: 'true' })
          .to_return(status: 204, body: '', headers: json_headers)
        traversed = stub_request(:delete, "#{base_url}/api/v1/#{slug}/evil/segment")

        result

        expect(encoded).to have_been_requested
        expect(traversed).not_to have_been_requested
      end
    end

    context 'when slug or name is blank or a bare dot-segment' do
      where(:slug, :name) do
        ''         | 'my-repo'
        '..'       | 'my-repo'
        'my-group' | '..'
      end

      with_them do
        it 'raises ArgumentError without contacting the token exchange or AR', :aggregate_failures do
          expect { result }.to raise_error(ArgumentError)
          expect(token_exchange).not_to have_received(:token_for)
        end
      end
    end

    context 'when a transport failure occurs on the DELETE' do
      before do
        stub_const('ArtifactRegistry::Transport::RETRY_OPTIONS', retry_options)
      end

      # DELETE left faraday-retry's allowlist so a replayed eviction cannot report 404 for a delete
      # that succeeded. The cost lands here: a lost response on a successful repository delete now
      # raises instead of being recovered by the replay's 404.
      it 'does not retry and issues the DELETE exactly once', :aggregate_failures do
        stub_request(:delete, repository_url).with(query: { destructive: 'true' }).to_timeout

        expect { result }.to raise_error(described_class::UnavailableError)
        expect(a_request(:delete, repository_url).with(query: { destructive: 'true' })).to have_been_made.once
      end
    end
  end

  def stub_ar_patch(status:, body: '')
    stub_request(:patch, repository_url).to_return(status: status, body: body, headers: json_headers)
  end

  def stub_ar_delete(status:, body: '')
    stub_request(:delete, repository_url)
      .with(query: { destructive: 'true' })
      .to_return(status: status, body: body, headers: json_headers)
  end
end
