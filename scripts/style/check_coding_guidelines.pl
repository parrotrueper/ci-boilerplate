#!/usr/bin/env perl
use strict;
use warnings;
use File::Find;
use File::Basename qw(basename dirname);

# CLI handling: allow zero args (use repo root and .codeguidelines),
# one arg (file or directory), or additional args for explicit exclude handling.
my $TARGET = shift;           # optional: file or directory to check
my @args = @ARGV;
my $arg_excludes;
my $arg_exclude_file;
my $EXCLUDE_LIST;
my $ROOT;
my $single_file_mode = 0;
my $single_file_path = '';

while (@args) {
    my $arg = shift @args;
    if ($arg =~ /^--exclude-file=(.*)$/) {
        $arg_exclude_file = $1;
    } elsif ($arg eq '--exclude-file') {
        $arg_exclude_file = shift @args if @args;
    } elsif (!defined $arg_excludes) {
        $arg_excludes = $arg;
    }
}

if (defined $TARGET) {
    if (-f $TARGET) {
        $single_file_mode = 1;
        $single_file_path = $TARGET;
        # use working dir as root for loading config when checking a single file
        $ROOT = '.';
    } elsif (-d $TARGET) {
        $ROOT = $TARGET;
    } else {
        # treat unknown target as a directory path string
        $ROOT = $TARGET;
    }
} else {
    $ROOT = '.';
}

my $guidelines_file = defined $arg_exclude_file ? $arg_exclude_file : "$ROOT/.codeguidelines";
# prefer a .codeguidelines in the current working directory if present
if (!defined $arg_exclude_file) {
    my $cwd_guidelines = "$ENV{PWD}/.codeguidelines";
    if (-f $cwd_guidelines) { $guidelines_file = $cwd_guidelines }
}
my @ignore_identifiers = ();
my @ignore_files = ();
my %IGNORE_FILES = ();
if (-f $guidelines_file) {
    my @ex;
    my @ign;
    my @ign_files;
    open my $gf, '<', $guidelines_file or do { warn "Can't open $guidelines_file: $!\n"; };
    if ($gf) {
        my $mode = '';
        while (my $l = <$gf>) {
            chomp $l;
            # skip fenced code markers or blank lines
            next if $l =~ /^```/;
            next if $l =~ /^\s*$/;
            if ($l =~ /^\s*exclude_dir_list\s*:/) { $mode = 'exclude'; next }
            if ($l =~ /^\s*ignore_identifier_list\s*:/) { $mode = 'ignore'; next }
            if ($l =~ /^\s*ignore_file_list\s*:/) { $mode = 'ignore_file'; next }
            # top-level new key cancels mode
            if ($l =~ /^\S/ && $mode) { $mode = ''; }
            if ($mode eq 'exclude' && $l =~ /^\s*[-]?\s*([^\s#]+)\s*$/) {
                push @ex, $1;
            }
            if ($mode eq 'ignore' && $l =~ /^\s*[-]?\s*([^\s#]+)\s*$/) {
                push @ign, $1;
            }
            if ($mode eq 'ignore_file' && $l =~ /^\s*[-]?\s*([^\s#]+)\s*$/) {
                push @ign_files, $1;
            }
        }
        close $gf;
    }
    if (@ex) { $EXCLUDE_LIST = join(',', @ex) }
    else { $EXCLUDE_LIST = 'test,build,vendor,.dependencies,test_support' }
    @ignore_identifiers = @ign if @ign;
    @ignore_files = @ign_files if @ign_files;
} elsif (defined $arg_excludes) {
    # if no guidelines file found, allow CLI wrapper to provide excludes
    $EXCLUDE_LIST = $arg_excludes;
} else {
    $EXCLUDE_LIST = 'test,build,vendor,.dependencies,test_support';
}
my %EXCLUDE = map { $_ => 1 } split /,/, $EXCLUDE_LIST;

# build a negative-lookahead pattern for identifier prefixes to ignore
my @neg_prefixes = ('__HAL_');
push @neg_prefixes, @ignore_identifiers if @ignore_identifiers;
my $neg_re = join '|', map { quotemeta } @neg_prefixes;
my $ignore_prefix_re = @ignore_identifiers ? join('|', map { quotemeta } @ignore_identifiers) : '';
# build file-ignore hash from parsed list
%IGNORE_FILES = map { $_ => 1 } @ignore_files if @ignore_files;

my $exit_code = 0;

sub print_err {
    my ($tag, $file, $line, $msg) = @_;
    my %COL = (
        'ENUM_MEMBER_STYLE' => "\e[33m",
        'LONG_IDENTIFIER'   => "\e[31m",
        'TYPEDEF_NAMING'    => "\e[36m",
        'FILENAME_TOO_LONG' => "\e[35m",
        'FILENAME_STYLE'    => "\e[34m",
    );
    my $color = $COL{$tag} // "\e[37m";
    my $reset = "\e[0m";
    printf "%s%s%s: %s:%d: %s\n", $color, $tag, $reset, $file, $line, $msg;
    $exit_code = 2;
}

sub process_file {
    my ($file) = @_;
    local $/ = undef;
    open my $fh, '<', $file or return;
    binmode $fh;
    my $content = <$fh>;
    close $fh;

    # Filename checks
    my $name = basename($file);
    my ($base) = $name =~ /^(.*?)(?:\.[^.]*?)?$/;
    if (length($base) > 12) {
        print_err('FILENAME_TOO_LONG', $file, 1, "base='$base' length=" . length($base));
    }
    unless ($base =~ /^[a-z][A-Za-z0-9]*$/) {
        print_err('FILENAME_STYLE', $file, 1, "base='$base' not camelCase starting lower");
    }

    # Per-line checks for long identifiers (>30), ignoring __HAL_
    my $ln = 0;
    my @dd_unit_testing_stack = (0);
    my %forbidden_headers = (
        'stdarg.h' => 'Rule 17.1',
        'setjmp.h' => 'Rule 21.4',
        'signal.h' => 'Rule 21.5',
        'stdio.h'  => 'Rule 21.6',
        'stdlib.h' => 'Rule 21.7',
        'time.h'   => 'Rule 21.10',
        'tgmath.h' => 'Rule 21.11',
        'fenv.h'   => 'Rule 21.12',
    );
    for my $line (split /\n/, $content) {
        $ln++;
        if ($line =~ /^\s*#\s*(ifdef|ifndef|if|elif)\b(.*)$/) {
            my ($directive, $expr) = ($1, $2);
            my $dd_branch = 0;
            if (($directive eq 'ifdef' || $directive eq 'if')
                && $expr =~ /\bDD_UNIT_TESTING\b/ && $expr !~ /!\s*defined\s*\(?\s*DD_UNIT_TESTING\s*\)?/) {
                $dd_branch = 1;
            }
            if ($directive eq 'elif') {
                pop @dd_unit_testing_stack if @dd_unit_testing_stack > 1;
            }
            push @dd_unit_testing_stack,
                ($dd_unit_testing_stack[-1] || $dd_branch);
        } elsif ($line =~ /^\s*#\s*else\b/) {
            my $prev = pop @dd_unit_testing_stack;
            push @dd_unit_testing_stack, ($dd_unit_testing_stack[-1] && !$prev);
        } elsif ($line =~ /^\s*#\s*endif\b/) {
            pop @dd_unit_testing_stack if @dd_unit_testing_stack > 1;
        }

        while ($line =~ /\b(?!$neg_re)([A-Za-z_][A-Za-z0-9_]{30,})\b/g) {
            print_err('LONG_IDENTIFIER', $file, $ln, $line =~ /\S/ ? $line : $1);
        }

        if (!$dd_unit_testing_stack[-1]
            && $line =~ /^\s*#\s*include\s*<([^>]+)>/) {
            my $included = $1;
            if (exists $forbidden_headers{$included}) {
                print_err('FORBIDDEN_HEADER', $file, $ln,
                          qq{#include <$included> is forbidden (${forbidden_headers{$included}})});
            }
        }
    }

    # Typedef name checks
    # First handle typedefs that include a brace-delimited body (struct/enum/union)
    while ($content =~ /typedef\s+(?:struct|enum|union)[^{]*\{.*?\}\s*([A-Za-z_][A-Za-z0-9_]*)\s*;/sg) {
        my $name = $1;
        my $pos = pos($content);
        my $line_no = 1 + (() = substr($content, 0, $pos) =~ /\n/g);
        # allow vendor/third-party MQTT typedefs / other listed prefixes to bypass naming check
        if ($ignore_prefix_re && $name =~ /^(?:$ignore_prefix_re)/) { next }
        unless ($name =~ /_t$/) {
            print_err('TYPEDEF_NAMING', $file, $line_no, qq{typedef name "$name" does not end with _t});
        }
    }

    # Remove brace-style typedefs (preserve newlines) then find simple typedefs
    my $tmp = $content;
    # Collect brace-style typedef matches first, then replace them in the copy so regex scanning
    # of simple typedefs isn't confused by inner semicolons.
    my @brace_matches;
    while ($content =~ /(typedef\s+(?:struct|enum|union)[^{]*\{.*?\}\s*[A-Za-z_][A-Za-z0-9_]*\s*;)/gs) {
        push @brace_matches, { str => $1, start => $-[0], len => length($1) };
    }
    for my $bm (@brace_matches) {
        my $m = $bm->{str};
        my $start = $bm->{start};
        my $len = $bm->{len};
        (my $rep = $m) =~ s/(?!\n)./ /gs;
        substr($tmp, $start, $len) = $rep;
    }
    while ($tmp =~ /typedef\b(.*?);/sg) {
        my $block = $1;
        my $pos = pos($tmp);
        my $line_no = 1 + (() = substr($tmp, 0, $pos) =~ /\n/g);
        if ($block =~ /([A-Za-z_][A-Za-z0-9_]*)\s*$/s) {
            my $name = $1;
            # allow vendor/third-party MQTT typedefs / other listed prefixes to bypass naming check
            if ($ignore_prefix_re && $name =~ /^(?:$ignore_prefix_re)/) { next }
            unless ($name =~ /_t$/) {
                print_err('TYPEDEF_NAMING', $file, $line_no, qq{typedef name "$name" does not end with _t});
            }
        }
    }

    # Enum member checks: strip comments then analyze members
    while ($content =~ /typedef\s+enum\b(?:\s*\w+)?\s*\{(.*?)\}/sg) {
        my $body = $1;
        my $pos = pos($content);
        my $line_no = 1 + (() = substr($content, 0, $pos) =~ /\n/g);

        # remove block and line comments inside the enum body
        $body =~ s{/\*.*?\*/}{}gs;
        $body =~ s{//.*?\n}{}g;

        # split conservatively on commas but allow for initializers containing braces/parentheses by
        # splitting on commas not inside braces or parentheses
        my @members = (); {
            my $buf = '';
            my $depth_paren = 0;
            my $depth_brace = 0;
            for my $ch (split //, $body) {
                if ($ch eq '(') { $depth_paren++ }
                elsif ($ch eq ')') { $depth_paren-- if $depth_paren>0 }
                elsif ($ch eq '{') { $depth_brace++ }
                elsif ($ch eq '}') { $depth_brace-- if $depth_brace>0 }
                if ($ch eq ',' && $depth_paren == 0 && $depth_brace == 0) {
                    push @members, $buf;
                    $buf = '';
                } else {
                    $buf .= $ch;
                }
            }
            push @members, $buf if $buf =~ /\S/;
        }

        for my $m (@members) {
            next unless defined $m;
            $m =~ s/^\s+|\s+$//g;
            next if $m eq '';
            # extract first identifier at start of member
                if ($m =~ /^([A-Za-z_][A-Za-z0-9_]*)/) {
                my $name = $1;
                # allow vendor/third-party MQTT enums / other listed prefixes to bypass style check
                if ($ignore_prefix_re && $name =~ /^(?:$ignore_prefix_re)/) { next }
                unless ($name =~ /^e[A-Z]/) {
                    print_err('ENUM_MEMBER_STYLE', $file, $line_no, qq{enum member "$name" does not match eCamelCase});
                }
            }
        }
    }
}

sub wanted {
    # prune excluded dirs by matching any directory component against the exclude list
    my $ex_re = join '|', map { quotemeta } keys %EXCLUDE;
    if (-d and $File::Find::name =~ m{/(?:$ex_re)(?:/|$)}) { $File::Find::prune = 1; return }
    return unless -f;
    return unless $_ =~ /\.(?:c|h)$/i;
    # also skip files whose path contains an excluded component
    if ($File::Find::name =~ m{/(?:$ex_re)(?:/|$)}) { return }
    # skip files explicitly listed in ignore_file_list (match on basename)
    my $bn = basename($File::Find::name);
    if (@ignore_files) {
        for my $ignf (@ignore_files) { return if $bn eq $ignf }
    }
    process_file($File::Find::name);
}

if ($single_file_mode) {
    # Respect ignore_file_list (match on basename) for single-file checks
    my $bn = basename($single_file_path);
    for my $ignf (@ignore_files) { if ($bn eq $ignf) { exit 0 } }
    process_file($single_file_path);
} else {
    find({ wanted => \&wanted, no_chdir => 1 }, $ROOT);
}

if ($exit_code == 0) {
    print "No violations found.\n";
}
exit $exit_code;
