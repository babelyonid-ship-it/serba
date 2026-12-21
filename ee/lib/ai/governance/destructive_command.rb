# frozen_string_literal: true

module Ai
  module Governance
    # Whether a shell command that an external agent ran deletes something, such as files, Git
    # history, branches, cloud resources or database tables. The GitLab CLI records every shell
    # call under the agent's one shell tool, such as Bash, so the tool name alone cannot say which
    # calls are Delete-category.
    #
    # It reads each simple command of a command line on its own, including those that `sh -c`,
    # `bash -c` or `eval` run, and the heredocs that a shell or SQL client reads. It does not expand
    # variables, aliases or command substitutions, so it errs towards false: a call it cannot read is
    # not counted as destructive.
    class DestructiveCommand
      # Words that run the command after them: `xargs` with arguments it reads, and the shell's
      # reserved words before the commands of a loop or condition.
      PREFIXES = %w[
        sudo doas command builtin exec nohup nice ionice time timeout env xargs
        if then elif else while until do ! {
      ].freeze
      # Options of those words that take a value as the next word, such as `sudo -u root`.
      PREFIX_OPTIONS_WITH_VALUE = %w[-u -g -D -I --user --group].freeze
      PREFIX_OPTION = /\A(-|\d+(\.\d+)?[smhd]?\z)/
      ASSIGNMENT = /\A[A-Za-z_][A-Za-z0-9_]*=/
      LOOKUP_OPTIONS = %w[-v -V].freeze
      SHELLS = %w[sh bash zsh dash ksh fish eval].freeze
      SHELL_SCRIPT_OPTION = /\A-[A-Za-z]*c[A-Za-z]*\z/
      SHELL_OPTIONS_WITH_VALUE = %w[-o +o -O +O --rcfile --init-file].freeze

      DELETING_COMMANDS = %w[rm rmdir unlink shred srm truncate wipefs].freeze
      # Subcommands that delete, among the first few words that are not options or their values.
      SUBCOMMAND_DELETES = {
        'kubectl' => %w[delete],
        'oc' => %w[delete],
        'helm' => %w[uninstall delete],
        'terraform' => %w[destroy rm],
        'tofu' => %w[destroy rm],
        'docker' => %w[rm rmi prune],
        'podman' => %w[rm rmi prune],
        'glab' => %w[delete],
        'gh' => %w[delete],
        'gcloud' => %w[delete rm],
        'gsutil' => %w[rm rb],
        'az' => %w[delete],
        'redis-cli' => %w[flushall flushdb del]
      }.freeze
      SUBCOMMAND_WORDS = 4
      # Options of those commands that take a value as the next word. Other options are read as
      # flags, so that `gsutil -m rm` still finds `rm`.
      OPTIONS_WITH_VALUE = {
        'kubectl' => %w[-n --namespace --context --kubeconfig --cluster --user -s --server],
        'oc' => %w[-n --namespace --context --kubeconfig --cluster --user -s --server],
        'helm' => %w[-n --namespace --kube-context --kubeconfig],
        'docker' => %w[-H --host -c --context --config -l --log-level],
        'podman' => %w[-H --host -c --context --config -l --log-level],
        'aws' => %w[--region --profile --output --endpoint-url --query --color --ca-bundle],
        'gcloud' => %w[--project --account --configuration --format --verbosity --zone --region],
        'gsutil' => %w[-o -h -u -i],
        'az' => %w[--subscription --output -o --query],
        'redis-cli' => %w[-h -p -a -n -u --user --pass],
        'glab' => %w[-R --repo],
        'gh' => %w[-R --repo]
      }.freeze
      # The GitLab and GitHub CLIs name the noun, then the verb, as in `glab repo delete`. Some nouns
      # have sub-nouns before the verb, as in `gh repo deploy-key delete` or `glab mr note draft delete`.
      NOUN_VERB_CLIS = %w[glab gh].freeze
      SUB_NOUNS = {
        'glab' => %w[note draft state repository tag scope],
        'gh' => %w[deploy-key autolink]
      }.freeze
      TERRAFORM = %w[terraform tofu].freeze
      # The AWS CLI names its deleting operations, such as `delete-stack`, with a prefix.
      AWS_DELETE_OPERATION = /\A(rm|rb|(delete|terminate|deregister|remove)-.+)\z/
      SQL_CLIENTS = %w[psql mysql mariadb sqlite3 clickhouse-client].freeze
      SQL_DELETE = /\b(drop\s+(table|database|schema|index|view)|truncate\s+table|delete\s+from)\b/i
      HTTP_CLIENTS = %w[curl glab gh].freeze
      HTTP_METHOD_OPTIONS = %w[-X --request --method].freeze
      HTTP_DELETE_OPTION = /\A(-X|--request=|--method=)delete\z/i
      # A redirection, such as `2>&1`, `>out.log` or `&>`, which is not an argument of the command.
      REDIRECTION = /\A(\d*[<>]|&>)/
      REDIRECTION_OPERATOR = /\A(\d*([<>]{1,2}|[<>]&)|&>>?)\z/
      FIND_EXEC_OPTIONS = %w[-exec -execdir -ok -okdir].freeze
      FIND_EXEC_ENDS = %w[; +].freeze

      # Git options that take a value as the next word, which is not the subcommand.
      GIT_OPTIONS_WITH_VALUE = %w[-C -c --git-dir --work-tree --namespace --exec-path].freeze
      GIT_BRANCH_DELETE_OPTIONS = %w[-d -D --delete].freeze
      GIT_TAG_DELETE_OPTIONS = %w[-d --delete].freeze
      GIT_STASH_DELETES = %w[drop clear].freeze
      GIT_PUSH_DELETE_OPTIONS = %w[--force --delete --mirror --prune].freeze
      GIT_PUSH_DELETE_REFSPEC = /\A[:+]/

      # An unquoted `#` that starts a word starts a comment, which runs to the end of the line. After a
      # closing `)` or backtick, bash reads `#` as part of the word, as in `echo $(date)#1`.
      COMMENT = /(?<![^\s;&|(])\#[^\n]*/
      # A separator, or a word made of unquoted characters, redirections such as `2>&1` or `&>`,
      # escapes and quoted strings. A comment ends a simple command, so it is a separator too.
      TOKEN = /
        (?<separator>&&|\|\||&(?!>)|[;|()\n`]|#{COMMENT.source}) |
        (?<word>(?:[<>]&|&>|[^\s;&|()`'"\\]|\\.|'[^']*'|"(?:[^"\\]|\\.)*")+)
      /mx
      WORD_PART = /'([^']*)'|"((?:[^"\\]|\\.)*)"|\\(.)|([^'"\\]+)/m
      DOUBLE_QUOTED_ESCAPE = /\\[$`"\\\n]/
      # An escaped character with the `#` that follows it in its word, as in `a\ #1`. After a backslash and
      # a newline, `#` is in the word only when the line ends in one, as in `a\` then `#1`.
      ESCAPE = /(?<=[^\s;&|(])\\\n\#*|\\(?:[^\n]\#*|\n)/
      # An escape, a quoted string, a comment or arithmetic such as `$(( (1 << 4) ))`, so that `<<` inside
      # one is skipped, or a heredoc operator. Its delimiter is the word after it without its quotes,
      # such as `EOF-1`, `\EOF` or `E"O"F`, but not a number.
      HEREDOC_OR_QUOTED = /
        #{ESCAPE.source} | '[^']*' | "(?:[^"\\]|\\.)*" | #{COMMENT.source} |
        \$?\(\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)\) |
        (?<start>(?<![<\d$(])<<(?!<)-?[ \t]*
          (?!\d)(?<delimiter>(?:[^\s;&|()<>'"\\`]|\\[^\n]|'[^'\n]*'|"(?:[^"\\\n]|\\[^\n])*")+))
      /mx

      # A backslash before a newline joins two lines, as in `sudo \` then `rm -rf build`, but not in single
      # quotes or a comment, which ends at its newline. Double-quoted joins are left to `unquote`.
      ESCAPE_QUOTED_OR_COMMENT = /#{ESCAPE.source}|'[^']*'|"(?:[^"\\]|\\.)*"|#{COMMENT.source}/m

      MAX_DEPTH = 3

      class << self
        # @note Every pattern is ASCII, so the command is read as bytes. String offsets then cost the
        #   same on multibyte input, which keeps the parsing linear.
        def destructive?(command)
          return false unless command.is_a?(String) && command.encoding.ascii_compatible?
          return false unless command.valid_encoding? && command.exclude?("\0")

          line_destructive?(command.b, 0)
        end

        private

        def line_destructive?(line, depth)
          return false if depth > MAX_DEPTH

          text, heredocs = split_heredocs(line)

          heredocs.any? { |reader, body| heredoc_destructive?(reader, body, depth) } ||
            simple_commands(joined_lines(text)).any? { |words| words_destructive?(without_prefixes(words), depth) }
        end

        def words_destructive?(words, depth)
          return false if words.empty?

          name = command_name(words.first)
          args = words.drop(1)
          return nested_destructive?(args, depth) if SHELLS.include?(name)

          deleting_command?(name, args) || subcommand_deletes?(name, args) ||
            (name == 'find' && find_deletes?(args, depth))
        end

        def command_name(word)
          word.split('/').last.to_s
        end

        def deleting_command?(name, args)
          DELETING_COMMANDS.include?(name) || name.start_with?('mkfs') ||
            (name == 'dd' && args.any? { |arg| arg.start_with?('of=') })
        end

        def subcommand_deletes?(name, args)
          return true if name == 'git' && git_deletes?(args)
          return true if HTTP_CLIENTS.include?(name) && http_delete?(args)
          return true if SQL_CLIENTS.include?(name) && args.any? { |arg| arg.match?(SQL_DELETE) }
          return true if TERRAFORM.include?(name) && args.include?('-destroy')

          return noun_verb_deletes?(name, args) if NOUN_VERB_CLIS.include?(name)

          words = subcommand_words(name, args)
          return words[1].to_s.match?(AWS_DELETE_OPERATION) if name == 'aws'

          SUBCOMMAND_DELETES.fetch(name, []).intersect?(words)
        end

        # @note The verb follows the noun, as in `glab repo delete`, or a sub-noun, as in
        #   `gh repo deploy-key delete`. Only the words before the first option after the noun name
        #   the command, so `glab mr create -t delete` is not a delete.
        def noun_verb_deletes?(name, args)
          _noun, *rest = command_words(args, OPTIONS_WITH_VALUE.fetch(name))
          verb = rest.drop_while { |word| SUB_NOUNS.fetch(name).include?(word) }.first

          SUBCOMMAND_DELETES.fetch(name).include?(verb)
        end

        # @note The value of an option such as `-R group/project` is skipped. Any other option ends
        #   the command's words, so `glab mr create -t delete` names no verb.
        def command_words(args, options_with_value)
          words = []
          index = 0

          while words.size < SUBCOMMAND_WORDS && index < args.size
            arg = args[index]
            if arg.start_with?('-')
              break unless options_with_value.include?(arg.split('=', 2).first)
            else
              words << arg.downcase
            end

            index += options_with_value.include?(arg) ? 2 : 1
          end

          words
        end

        # @note The value of an option, such as `kubectl -n delete get pods`, is not a subcommand.
        def subcommand_words(name, args)
          options_with_value = OPTIONS_WITH_VALUE.fetch(name, [])

          [nil, *args].each_cons(2).filter_map do |previous, arg|
            arg.downcase unless arg.start_with?('-') || options_with_value.include?(previous)
          end.first(SUBCOMMAND_WORDS)
        end

        # @note `sh -c 'rm -rf build'` and `eval 'rm -rf build'` run their argument as a command line.
        def nested_destructive?(args, depth)
          script = shell_script(args) || args.join(' ')
          return false if script.blank?

          line_destructive?(script, depth + 1)
        end

        # @note The script of `-c` comes among the shell's options, before a script file and its
        #   arguments.
        def shell_script(args)
          index = 0

          while args[index].to_s.start_with?('-', '+')
            return args[index + 1] if args[index].match?(SHELL_SCRIPT_OPTION)

            index += SHELL_OPTIONS_WITH_VALUE.include?(args[index]) ? 2 : 1
          end
        end

        # @note The prefix's own options, such as `sudo -u root` or `timeout 10`, come before the
        #   command it runs. `command -v rm` looks the command up without running it.
        def without_prefixes(words)
          loop do
            words = words.drop_while { |word| word.match?(ASSIGNMENT) }
            prefix = command_name(words.first.to_s)
            return words unless PREFIXES.include?(prefix)
            return [] if prefix == 'command' && LOOKUP_OPTIONS.include?(words[1])

            words = words.drop(1)
            words = words.drop(prefix_option_size(words.first)) while prefix_option?(words.first)
          end
        end

        def prefix_option_size(word)
          PREFIX_OPTIONS_WITH_VALUE.include?(word) ? 2 : 1
        end

        def prefix_option?(word)
          word.to_s.match?(PREFIX_OPTION)
        end

        def find_deletes?(args, depth)
          return true if args.include?('-delete')

          exec_at = args.index { |arg| FIND_EXEC_OPTIONS.include?(arg) }
          return false unless exec_at

          command = args.drop(exec_at + 1).take_while { |arg| FIND_EXEC_ENDS.exclude?(arg) }
          depth < MAX_DEPTH && words_destructive?(without_prefixes(command), depth + 1)
        end

        def git_deletes?(args)
          subcommand, *options = without_leading_options(args, GIT_OPTIONS_WITH_VALUE)
          git_subcommand_deletes?(subcommand, options)
        end

        def without_leading_options(args, options_with_value)
          index = 0
          index += options_with_value.include?(args[index]) ? 2 : 1 while args[index].to_s.start_with?('-')

          args.drop(index)
        end

        def git_subcommand_deletes?(subcommand, options)
          case subcommand
          when 'rm' then true
          when 'push' then options.any? { |option| git_push_deletes?(option) }
          when 'reset' then options.include?('--hard')
          when 'clean' then options.any? { |option| option == '--force' || short_flag?(option, 'f') }
          when 'branch' then GIT_BRANCH_DELETE_OPTIONS.intersect?(options)
          when 'tag' then GIT_TAG_DELETE_OPTIONS.intersect?(options)
          when 'stash' then GIT_STASH_DELETES.include?(options.first)
          else false
          end
        end

        # @note A forced push rewrites the remote's history, and a push of `:ref` or with `--delete`
        #   removes the remote ref.
        def git_push_deletes?(option)
          option.start_with?(*GIT_PUSH_DELETE_OPTIONS) || option.match?(GIT_PUSH_DELETE_REFSPEC) ||
            short_flag?(option, 'f') || short_flag?(option, 'd')
        end

        def http_delete?(args)
          args.each_cons(2).any? { |option, value| HTTP_METHOD_OPTIONS.include?(option) && value.casecmp?('delete') } ||
            args.any? { |arg| arg.match?(HTTP_DELETE_OPTION) }
        end

        def short_flag?(option, flag)
          option.match?(/\A-[A-Za-z]+\z/) && option.include?(flag)
        end

        # @note Quotes group words and are removed. Unquoted `;`, `&`, `|`, newlines, parentheses and
        #   backticks end a simple command.
        def simple_commands(line)
          line.scan(TOKEN).each_with_object([[]]) do |(separator, word), commands|
            if separator
              commands << [] unless commands.last.empty?
            else
              commands.last << unquote(word)
            end
          end.reject(&:empty?)
        end

        # @note In double quotes, a backslash escapes only `$`, a backtick, `"`, `\` and a newline, which it
        #   joins to the next line. Before any other character, bash keeps it, as in the delimiter `"E\OF"`.
        def unquote(word)
          word.scan(WORD_PART).map do |single, double, escaped, plain|
            single || double&.gsub(DOUBLE_QUOTED_ESCAPE) { |escape| escape == "\\\n" ? '' : escape[1] } ||
              escaped || plain
          end.join
        end

        # @note Returns the line without its heredoc bodies, and each body with the words of the
        #   command that reads it.
        def split_heredocs(line)
          text = +''
          heredocs = []
          position = 0

          loop do
            start = heredoc_start(line, position)
            body_from = start && line.index("\n", start.end(0))
            break unless body_from

            reader = heredoc_reader(line[position...start.begin(0)], line[start.end(0)...body_from])
            text << line[position..body_from]
            body, position = heredoc_body(line, body_from + 1, unquote(start[:delimiter]))
            heredocs << [reader, body]
          end

          [text << line[position..].to_s, heredocs]
        end

        # @note The body goes to the command that owns the heredoc. A shell or SQL client runs it, as
        #   in `bash <<'EOF' 2>&1 | tail`. Another command, as in `cat <<'EOF' | bash`, passes it to
        #   the command after its pipe.
        def heredoc_reader(before, after)
          owner = without_prefixes(simple_commands(joined_lines(before)).last || [])
          return owner if body_runner?(owner)

          piped = piped_command(joined_lines(after))
          piped ? without_prefixes(piped) : owner
        end

        # @note Lines are joined outside heredoc bodies only, so a body line that ends in a backslash
        #   keeps the delimiter after it.
        def joined_lines(text)
          text.gsub(ESCAPE_QUOTED_OR_COMMENT) { |match| match.delete_prefix("\\\n") }
        end

        def body_runner?(words)
          name = command_name(words.first.to_s)
          SHELLS.include?(name) || SQL_CLIENTS.include?(name)
        end

        # @note Only a pipe right after the owner's command passes the body on, not one after `;`,
        #   `&&` or `||`.
        def piped_command(after)
          position = 0

          loop do
            match = TOKEN.match(after, position)
            return unless match

            separator = match[:separator]
            position = match.end(0)
            next unless separator

            return separator == '|' ? simple_commands(after[position..]).first : nil
          end
        end

        def heredoc_start(line, position)
          loop do
            match = HEREDOC_OR_QUOTED.match(line, position)
            return match if match.nil? || match[:start]

            position = match.end(0)
          end
        end

        def heredoc_body(line, from, delimiter)
          position = from

          while position < line.size
            row_end = line.index("\n", position) || line.size
            return [line[from...position], row_end + 1] if line[position...row_end].strip == delimiter

            position = row_end + 1
          end

          [line[from..], line.size]
        end

        # @note `cat > deploy.sh <<'EOF'` writes its body, but a shell without a script file or an SQL
        #   client runs it.
        def heredoc_destructive?(reader, body, depth)
          name = command_name(reader.first.to_s)
          args = without_redirections(reader.drop(1))
          return line_destructive?(body, depth + 1) if SHELLS.include?(name) && args.all? { |arg| arg.start_with?('-') }

          SQL_CLIENTS.include?(name) && body.match?(SQL_DELETE)
        end

        # @note An operator on its own, such as `2>` in `bash 2> err.log`, takes the next word as its
        #   target.
        def without_redirections(args)
          kept = []
          skip = false

          args.each do |arg|
            if skip
              skip = false
            elsif arg.match?(REDIRECTION)
              skip = arg.match?(REDIRECTION_OPERATOR)
            else
              kept << arg
            end
          end

          kept
        end
      end
    end
  end
end
