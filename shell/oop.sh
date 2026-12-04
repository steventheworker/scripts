# Remove commands from the history file without changing the shell's history list.
# `oop` itself is ignored so it does not become the next command to remove.
case ${HISTORY_IGNORE:-} in
    *oop*) ;;
    *) export HISTORY_IGNORE="${HISTORY_IGNORE:+${HISTORY_IGNORE}|}oop(| *)" ;;
esac

oop() {
    emulate -L zsh

    # History may contain bytes that are invalid in the current UTF-8 locale.
    # Keep awk in byte mode for the entire function, not just one invocation.
    local LC_ALL=C
    export LC_ALL

    local histfile=${HISTFILE:-$HOME/.zsh_history}
    local count match raw_targets targets rewritten line
    local first_event last_event current_line

    if [[ ! -f $histfile || ! -r $histfile || ! -w $histfile ]]; then
        print -u2 "oop: history file is not writable: $histfile"
        return 1
    fi

    if (( $# == 0 )); then
        count=1
    elif (( $# == 1 )) && [[ $1 == <-> ]]; then
        count=$1
        if (( count == 0 )); then
            print -u2 'oop: count must be greater than zero'
            return 1
        fi
    else
        match="$*"
        if [[ -z $match ]]; then
            print -u2 'oop: match string must not be empty'
            return 1
        fi
    fi

    rewritten=$(command mktemp "${histfile}.oop.XXXXXX") || {
        print -u2 'oop: could not create a temporary history file'
        return 1
    }

    if [[ -n ${match:-} ]]; then
        # Use Perl in raw mode: history can contain bytes that are invalid
        # UTF-8, which makes macOS awk fail even when LC_ALL=C is set.
        # Match the complete command line, not a substring of it.
        OOP_MATCH=$match command perl -C0 -e '
            binmode ARGV, ":raw";
            binmode STDOUT, ":raw";
            my $match = $ENV{"OOP_MATCH"};
            while (my $line = <>) {
                (my $command = $line) =~ s/^(?:: ?)?[0-9]+:[0-9]+;//;
                $command =~ s/\n\z//;
                print $line unless $command eq $match;
            }
        ' "$histfile" >| "$rewritten" || {
            command rm -f "$rewritten"
            print -u2 'oop: could not filter the history file'
            return 1
        }
    else
        raw_targets=$(command mktemp "${histfile}.oop-targets.XXXXXX") || {
            command rm -f "$rewritten"
            print -u2 'oop: could not create a temporary target file'
            return 1
        }
        targets=$(command mktemp "${histfile}.oop-targets-filtered.XXXXXX") || {
            command rm -f "$rewritten" "$raw_targets"
            print -u2 'oop: could not create a temporary target file'
            return 1
        }

        # HISTORY_IGNORE keeps `oop` out of the file. It can still be the
        # current fc event, so detect and step past it before selecting the
        # last N commands. zsh's negative fc syntax is not a count; use IDs.
        last_event=$HISTCMD
        current_line=$(builtin fc -ln "$last_event" 2>/dev/null)
        if [[ $current_line == oop || $current_line == 'oop '* ]]; then
            (( last_event-- ))
        fi
        first_event=$(( last_event - count + 1 ))
        builtin fc -ln "$first_event" "$last_event" >| "$raw_targets" || {
            command rm -f "$rewritten" "$raw_targets" "$targets"
            print -u2 'oop: not enough commands in the session history'
            return 1
        }

        # Do not remove an older matching line when a command was itself
        # excluded from the history file (for example by HISTORY_IGNORE).
        while IFS= read -r line; do
            [[ -z $line ]] && continue
            [[ $line == ' '* ]] && continue
            if [[ -n ${HISTORY_IGNORE:-} && $line = ${~HISTORY_IGNORE} ]]; then
                continue
            fi
            print -r -- "$line" >> "$targets"
        done < "$raw_targets"

        command rm -f "$raw_targets"

        if [[ ! -s $targets ]]; then
            command rm -f "$rewritten" "$targets"
            return 0
        fi

        # Remove the latest occurrence for each target. This handles repeated
        # commands and avoids deleting an older duplicate when possible.
        # Read and write raw bytes so malformed UTF-8 cannot abort the
        # rewrite. Keep the original record when it is not being removed.
        command perl -C0 - "$targets" "$histfile" >| "$rewritten" <<'PERL'
use strict;
use warnings;

my ($targets_path, $history_path) = @ARGV;
my %wanted;

open my $targets, '<:raw', $targets_path or die "$targets_path: $!";
while (my $line = <$targets>) {
    $line =~ s/\n\z//;
    $wanted{$line}++;
}
close $targets or die "$targets_path: $!";

open my $history, '<:raw', $history_path or die "$history_path: $!";
my @records = <$history>;
close $history or die "$history_path: $!";

my @remove;
for (my $i = $#records; $i >= 0; $i--) {
    my $command = $records[$i];
    $command =~ s/\n\z//;
    $command =~ s/^(?:: ?)?[0-9]+:[0-9]+;//;
    if ($wanted{$command}) {
        $wanted{$command}--;
        $remove[$i] = 1;
    }
}

binmode STDOUT, ':raw';
for (my $i = 0; $i <= $#records; $i++) {
    print $records[$i] unless $remove[$i];
}
PERL
        if (( $? != 0 )); then
            command rm -f "$rewritten" "$targets"
            print -u2 'oop: could not rewrite the history file'
            return 1
        fi
        command rm -f "$targets"
    fi

    if command cmp -s "$histfile" "$rewritten"; then
        command rm -f "$rewritten"
        return 0
    fi

    command mv "$rewritten" "$histfile" || {
        command rm -f "$rewritten"
        print -u2 "oop: could not replace $histfile"
        return 1
    }
}

