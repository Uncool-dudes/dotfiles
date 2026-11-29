{ config, pkgs, ... }:
{
  programs.gh = {
    enable = true;
    settings = {
      git_protocol = "ssh";
      prompt = "enabled";
      color_labels = "enabled";
      pager = "delta";
      editor = config.home.sessionVariables.EDITOR;
      telemetry = "disabled";
      aliases = {
        co = "pr checkout";
        draft = "pr create --draft --fill";
        prs = "pr list --author @me";
        ready = "pr ready";
        approve-tushar = "!GH_TOKEN=$(op read 'op://Ratch/Tushar PAT Token/credential') gh pr review --approve \"$@\"";
        reviewer = "pr edit --add-reviewer";
      };
    };
    extensions = [
      pkgs.gh-poi
      pkgs.gh-markdown-preview
      pkgs.gh-stack

      # Approve from any directory: a PR URL or owner/repo#N, or no args to pick
      # from open PRs (not yours, not yet reviewed by you) across your account
      # and orgs. The search takes ~3s, so the picker opens on the last result
      # set and swaps in fresh results when they land.
      (pkgs.writeShellApplication {
        name = "gh-approve";
        derivationArgs.pname = "gh-approve";
        runtimeInputs = [
          pkgs.gh
          pkgs.fzf
        ];
        text = ''
          cache=''${XDG_CACHE_HOME:-$HOME/.cache}/gh-approve.tsv

          if [ "''${1:-}" = __fetch ]; then
            owners=()
            while read -r o; do owners+=(--owner "$o"); done \
              < <(gh api user --jq .login; gh api user/orgs --jq '.[].login')
            mkdir -p "$(dirname "$cache")"
            # Offline or rate-limited: keep showing the stale list, not an empty one.
            if gh search prs --state=open "''${owners[@]}" --limit 200 \
                --json url,number,title,repository,author \
                --jq '.[] | [.url, "\(.repository.nameWithOwner)#\(.number)", .author.login, .title] | @tsv' \
                -- -author:@me -reviewed-by:@me >"$cache.tmp"; then
              mv "$cache.tmp" "$cache"
            fi
            cat "$cache"
            exit
          fi

          if [ $# -gt 0 ]; then
            if [[ $1 =~ ^([^/#]+/[^#]+)#([0-9]+)$ ]]; then
              set -- "''${BASH_REMATCH[2]}" -R "''${BASH_REMATCH[1]}" "''${@:2}"
            fi
            exec gh pr review --approve "$@"
          fi

          [ -f "$cache" ] || : >"$cache"
          # fzf exits non-zero on Esc; that's a cancel, not an error.
          picked=$(fzf --multi --delimiter='\t' --with-nth=2.. \
              --header 'tab: multi-select, enter: approve' \
              --bind "start:reload($0 __fetch)" \
              --preview 'gh pr view {1}; echo; gh pr diff {1} --name-only' \
              <"$cache" | cut -f1) || exit 0

          while read -r url; do
            gh pr review "$url" --approve &
          done <<<"$picked"
          wait
          # Approved PRs stay open; drop them so the next instant view is right.
          grep -vFf <(printf '%s\n' "$picked") "$cache" >"$cache.tmp" || true
          mv "$cache.tmp" "$cache"
        '';
      })

      (pkgs.writeShellApplication {
        name = "gh-delete-repo";
        derivationArgs.pname = "gh-delete-repo";
        runtimeInputs = [ pkgs.gh ];
        text = ''
          confirm=
          pattern=

          while [ $# -gt 0 ]; do
            case "$1" in
            -y|--yes) confirm=1 ;;
            -h|--help)
              echo "Usage: gh delete-repo [-y] <owner>/<name>"
              exit 0 ;;
            *) pattern="$1" ;;
            esac
            shift 1
          done

          if [[ $pattern != */* ]]; then
            echo "error: argument must be prefixed with \`<owner>/\`" >&2
            exit 1
          fi

          owner="''${pattern%/*}"
          pattern="''${pattern#*/}"
          exact=1
          [[ $pattern == *"*"* ]] && exact=

          if [[ -n $confirm && -z $exact ]]; then
            echo "error: cannot use \`--yes\` with name pattern" >&2
            exit 1
          fi

          repos=()
          if [ -n "$exact" ]; then
            repos=( "$owner/$pattern" )
          else
            pattern="$(sed 's/\./\\./g; s/\*/.\\{0,\\}/g' <<<"''${pattern}")"
            while IFS=$'\t' read -r repo _; do
              if grep -q "^''${pattern}$" <<<"''${repo#*/}"; then
                repos+=( "$repo" )
              fi
            done < <(gh repo list "$owner" --limit 999)
          fi

          for repo in "''${repos[@]}"; do
            if [ -z "$confirm" ]; then
              read -p "Delete repository ''${repo}? (y/N) " -n 1 -r
              echo
              [[ $REPLY =~ ^[Yy]$ ]] || continue
            fi
            gh api -X DELETE "repos/$repo" -i
          done
        '';
      })

      (pkgs.writeShellApplication {
        name = "gh-repo-collab";
        derivationArgs.pname = "gh-repo-collab";
        runtimeInputs = [ pkgs.gh ];
        text = ''
          usage() {
            echo "Usage: gh repo-collab list [<repo>]"
            echo "       gh repo-collab add <repo> <handle> [--permission {pull|triage|push|maintain|admin}]"
            echo "       gh repo-collab remove <repo> <handle>"
          }

          list() {
            local repo='{owner}/{repo}'
            [ $# -eq 0 ] || repo="$1"
            gh api --paginate "repos/$repo/collaborators" --template \
              '{{- range . -}}{{- tablerow .login "" -}}{{- end -}}'
          }

          add() {
            local repo user
            local args=(--silent)
            while [ $# -gt 0 ]; do
              case "$1" in
                --permission) args+=(-f permission="$2"); shift 2 ;;
                *)
                  if [ -z "$repo" ]; then repo="$1"; shift 1
                  elif [ -z "$user" ]; then user="$1"; shift 1
                  else echo "invalid argument: $1" >&2; return 1; fi ;;
              esac
            done
            [ -n "$repo" ] || { usage >&2; return 1; }
            if [[ $user == */* ]]; then
              gh api --method=PUT "orgs/''${repo%/*}/teams/''${user#*/}/repos/$repo" "''${args[@]}"
            else
              gh api --method=PUT "repos/$repo/collaborators/$user" "''${args[@]}"
            fi
          }

          remove() {
            local repo="$1" user="$2"
            if [[ $user == */* ]]; then
              gh api --method=DELETE "orgs/''${repo%/*}/teams/''${user#*/}/repos/$repo" --silent
            else
              gh api --method=DELETE "repos/$repo/collaborators/$user" --silent
            fi
          }

          cmd="$1"; [ $# -eq 0 ] || shift 1
          case "$cmd" in
            -h|--help) usage ;;
            add)    add "$@" ;;
            remove) remove "$@" ;;
            list)   list "$@" ;;
            *)      usage >&2; exit 1 ;;
          esac
        '';
      })
    ];
  };

  programs.gh-dash = {
    enable = true;
    settings = {
      prSections = [
        {
          title = "My PRs";
          filters = "is:open author:@me";
        }
        {
          title = "Needs my review";
          filters = "is:open review-requested:@me";
        }
        {
          title = "ratchio";
          filters = "is:open org:ratchio";
        }
        {
          title = "Uncool-dudes";
          filters = "is:open org:Uncool-dudes";
        }
        {
          title = "apaag-solutions-lab";
          filters = "is:open org:apaag-solutions-lab";
        }
      ];
      issuesSections = [
        {
          title = "My Issues";
          filters = "is:open author:@me";
        }
        {
          title = "ratchio";
          filters = "is:open org:ratchio";
        }
        {
          title = "Uncool-dudes";
          filters = "is:open org:Uncool-dudes";
        }
        {
          title = "apaag-solutions-lab";
          filters = "is:open org:apaag-solutions-lab";
        }
      ];
      defaults = {
        preview.open = true;
        refetchIntervalMinutes = 30;
      };
      pager.diff = "delta";
    };
  };
}
