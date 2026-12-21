# frozen_string_literal: true

class SnippetBlobPresenter < BlobPresenter
  include GitlabRoutingHelper
  extend Gitlab::SafeRequestStore::RequestCache

  delegator_override_with Gitlab::Utils::StrongMemoize # This module inclusion is expected. See https://gitlab.com/gitlab-org/gitlab/-/issues/352884.

  presents ::SnippetBlob

  request_cache_key { [snippet.id, blob.id, blob.path] }

  request_cache :plain_data
  request_cache :raw_plain_data
  request_cache(:rich_data) { current_user&.id if respond_to?(:current_user) }

  def rich_data
    return unless blob.rich_viewer
    # Server-side viewers read the whole blob, which for a database-backed snippet is the
    # full `content` rather than the capped `display_data`.
    return if blob.rich_viewer.too_large?

    render_rich_partial
  end

  def raw_path
    snippet_blob_raw_route(only_path: true)
  end

  def raw_url
    snippet_blob_raw_route
  end

  def raw_directory
    "#{raw_path.rpartition('/').first}/"
  end

  def raw_plain_data
    return if blob.binary?

    display_data
  end

  private

  # @note Cap the data used for snippets that are backed by the database rather than gitaly.
  def display_data
    @display_data ||= begin
      data = blob.data
      limit = Gitlab::Git::Blob::MAX_DATA_DISPLAY_SIZE

      if data && data.bytesize > limit
        data.byteslice(0, limit).scrub('')
      else
        data
      end
    end
  end

  def limited_blob_data(to: nil)
    return super if to.present?

    display_data
  end

  def all_lines
    @all_lines ||= display_data.lines
  end

  def snippet
    blob.container
  end

  def gitattr_language
    nil
  end

  def render_rich_partial
    renderer.render(
      "projects/blob/viewers/_#{blob.rich_viewer.partial_name}",
      locals: { viewer: blob.rich_viewer, blob: blob, blob_raw_path: raw_path, blob_raw_url: raw_url, parent_dir_raw_path: raw_directory },
      layout: false
    )
  end

  def renderer
    proxy = Warden::Proxy.new({}, Warden::Manager.new({})).tap do |proxy_instance|
      proxy_instance.set_user(current_user, scope: :user)
    end

    ApplicationController.renderer.new('warden' => proxy)
  end

  def snippet_blob_raw_route(only_path: false)
    return gitlab_raw_snippet_url(snippet, only_path: only_path) unless snippet.repository_exists?

    gitlab_raw_snippet_blob_url(snippet, blob.path, only_path: only_path)
  end
end

SnippetBlobPresenter.prepend_mod
