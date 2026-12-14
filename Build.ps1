param(
    # the book project folder to build (kept outside of this project)
    [string]$BookFolder
)

# Resolve the book folder
if ([string]::IsNullOrWhiteSpace($BookFolder))
    {
    Write-Host -ForegroundColor Red "Please specify the book project folder to build (e.g., pwsh -File Build.ps1 -BookFolder ~/Novels/MyBook)."
    exit 1
    }
if ($BookFolder.StartsWith('~'))
    { $BookFolder = Join-Path $HOME $BookFolder.Substring(1).TrimStart('/', '\') }
$resolvedFolder = Resolve-Path -LiteralPath $BookFolder -ErrorAction SilentlyContinue
if (-not $resolvedFolder -or -not (Test-Path -LiteralPath $resolvedFolder.ProviderPath -PathType Container))
    {
    Write-Host -ForegroundColor Red "Book folder '$BookFolder' not found."
    exit 1
    }
$bookDir = $resolvedFolder.ProviderPath.TrimEnd('/', '\')
$bookName = Split-Path -Leaf $bookDir      # used to name the output files
$outputDir = "$bookDir/Fiction-Publisher-Output"
# marks the output folder as created by this script (so that it is safe to delete on the next build)
$outputMarker = "$outputDir/.fiction-publisher-output"
# Working folder for processing the source files.
# It is inside the output folder, so nothing in the book's own folder is overwritten.
# If the build fails, it is left in place so that the generated files can be reviewed.
$buildDir = "$outputDir/build"
# pandoc's errors and warnings (e.g., from LaTeX) are saved here
$buildLog = "$outputDir/$bookName Build Errors.log"

$q1 = [char] 0x201C  # left smart double quote
$q2 = [char] 0x201D  # right smart double quote
$sq1 = [char] 0x2018 # left smart single quote
$sq2 = [char] 0x2019 # right smart single quote
$gm1 = [char] 0x00AB # left Guillemet
$agrave = [char] 0x00C0 # A with grave
$oumlauts = [char] 0x00D6 # O with umlauts
$ostroke = [char] 0x00D8 # O with stroke
$yacute = [char] 0x00DD # Y with acute
$ellipsis = [char] 0x2026 # ellipsis
$endash = [char] 0x2013 # en dash

# YAML header at the start of a markdown file (removed before building)
$yamlHeaderPattern = '^(---(\r\n|\r|\n))?([\w]+:.+(\r\n|\r|\n))+(---)?(\r\n|\r|\n){2,}'

# Returns the markdown files under a folder in a stable order (folders and files are numbered to control their order).
function Get-MarkdownFiles
    {
    param([string]$Folder)
    $files = [string[]][IO.Directory]::GetFiles($Folder, "*.md", [IO.SearchOption]::AllDirectories)
    $keys = [string[]]($files | ForEach-Object { $_ -replace '[\\/]', [string][char]1 })
    [Array]::Sort($keys, $files, [StringComparer]::OrdinalIgnoreCase)
    return $files
    }

# Records a formatting issue for each match of '$Pattern' in the file being reviewed ($content).
# Uses the enclosing script's $content, $lineStarts, $lineOffset, $displayPath and $WarningList.
# '{0}' in the message is replaced with the matched text.
function Test-FormatIssue
    {
    param(
        [string]$Pattern,
        [string]$Message,
        [switch]$CaseSensitive,
        [int]$ValueGroup = 0,   # which regex group is shown in the message
        [int]$IndexGroup = 0    # which regex group determines the reported line
        )

    $options = If ($CaseSensitive) { [Text.RegularExpressions.RegexOptions]::None } Else { [Text.RegularExpressions.RegexOptions]::IgnoreCase }
    foreach ($match in [regex]::Matches($content, $Pattern, $options))
        {
        # find the line that the match starts on (a miss returns the complement of the next line's index)
        $lineIndex = [Array]::BinarySearch($lineStarts, $match.Groups[$IndexGroup].Index)
        If ($lineIndex -lt 0)
            { $lineIndex = -$lineIndex - 2 }
        $lineNumber = 1 + $lineOffset + $lineIndex
        $matchedText = $match.Groups[$ValueGroup].Value -replace '\r\n|\r|\n', '\n'
        $WarningList.Add([pscustomobject]@{ File = $displayPath; Line = $lineNumber; Message = ($Message -f $matchedText) })
        }
    }

# Runs pandoc and stops the build if it fails.
# Any messages from pandoc are shown and also added to the build log (under a heading naming the file being built).
function Invoke-Pandoc
    {
    $messages = @(& pandoc @args 2>&1 | ForEach-Object { $line = $_.ToString(); Write-Host $line; $line })
    $exitCode = $LASTEXITCODE
    if ($messages.Count)
        {
        $outputIndex = [Array]::IndexOf($args, '-o')
        $target = If ($outputIndex -ge 0 -and $outputIndex + 1 -lt $args.Count) { Split-Path -Leaf $args[$outputIndex + 1] } Else { 'pandoc' }
        # xdvipdfmx (the PDF output driver) always prints "stdin -> ... bytes written" progress lines.
        # These aren't warnings, so drop them to avoid a false-positive "pandoc reported warnings" message.
        $realMessages = @($messages | Where-Object { $_ -notmatch '^stdin ->' -and $_ -notmatch '^\d+\s+bytes written$' -and $_ -notmatch '^(\[\d+\]\s*)+$' })
        if ($realMessages.Count)
            {
            @("== $target ==") + $realMessages + @('') | Out-File -Append -LiteralPath $buildLog
            }
        }
    if ($exitCode -ne 0)
        {
        Write-Host -ForegroundColor Red "pandoc failed (exit code $exitCode) while processing '$bookName'. Please review 'Fiction-Publisher-Output/$bookName Build Errors.log'."
        Write-Host -ForegroundColor Red "The generated files that were being built are in '$buildDir'."
        Set-Location "$PSScriptRoot"
        exit 1
        }
    }

# The default drop cap position: after a top-level heading, and after any chapter subtitle, epigraph, and full-page illustrations that follow it
$dropCapPrefix = '(^[\s]*#[^\r\n]+[\r\n]+(?:[ \t]*!\[[^\]\r\n]*\]\([^)\s]+\)\{[ \t]*\.full-page[ \t]*\}[ \t]*[\r\n]+|:::+[ \t]*(?:subtitle|epigraph)[ \t]*\r?\n[\s\S]*?\r?\n:::+[ \t]*[\r\n]+)*)'

# Adds a LaTeX drop cap to the first word after '$Prefix' (a regex with one group, by default a top-level heading).
# Note that a leading quotation mark at start of paragraph will be removed, per Chicago Manual of Style.
function Add-PrintDropCap
    {
    param([string]$Content, [string]$Style, [string]$Prefix = $dropCapPrefix)
    $quote = "[$sq1'`"$q1$gm1 ]?"

    # romance style is oblique, so need some special commands for certain letters to look nice
    if ($Style -eq 'romance')
        {
        $Content = $Content -replace "$Prefix$quote([ACEIKLMRSTUXZ$agrave-$oumlauts$ostroke-$yacute])([\w'$sq2]*[\s,])",
                            '$1\lettrine{$2}{$3}'

        # 'G' has a lengthy descender with the font that we use for romance
        $Content = $Content -replace "$Prefix$quote([G])([\w'$sq2]*[\s,])",
                            '$1\lettrine[findent=.5em, nindent=0em, depth=1]{$2}{$3}'

        $Content = $Content -replace "$Prefix$quote([BH])([\w'$sq2]*[\s,])",
                            '$1\lettrine[findent=.5em, nindent=0em]{$2}{$3}'

        $Content = $Content -replace "$Prefix$quote([DFJNOPQVWY])([\w'$sq2]*[\s,])",
                            '$1\lettrine[findent=.5em, nindent=-.5em]{$2}{$3}'
        }
    elseif ($Style -ne 'none')
        {
        $Content = $Content -replace "$Prefix$quote([A-Z$agrave-$oumlauts$ostroke-$yacute])([\w'$sq2]*[\s,])",
                            '$1\lettrine{$2}{$3}'
        }
    return $Content
    }

# Removes the chapter heading artwork from an ePub's table of contents
# (Pandoc copies the whole heading into it, including the image)
function Remove-EpubTocChapterImage
    {
    param([string]$EpubPath)
    $zip = [IO.Compression.ZipFile]::Open($EpubPath, [IO.Compression.ZipArchiveMode]::Update)
    try
        {
        foreach ($entry in @($zip.Entries | Where-Object { $_.FullName -match '(^|/)nav\.xhtml$' }))
            {
            $stream = $entry.Open()
            try
                {
                $reader = [IO.StreamReader]::new($stream, [Text.UTF8Encoding]::new($false), $false, 4096, $true)
                $nav = $reader.ReadToEnd()
                $reader.Dispose()
                $cleaned = $nav -replace '<img\b[^>]*\bclass="chapter-image"[^>]*/>\s*', ''
                if ($cleaned -ne $nav)
                    {
                    $stream.SetLength(0)
                    $bytes = [Text.UTF8Encoding]::new($false).GetBytes($cleaned)
                    $stream.Write($bytes, 0, $bytes.Length)
                    }
                }
            finally
                { $stream.Dispose() }
            }
        }
    finally
        { $zip.Dispose() }
    }

# Adds the publisher logo to an ePub, where its title page shows it as media/publisher-logo.png (or .jpg)
# (Pandoc only includes images from the book's text, not ones in the template)
function Add-EpubPublisherLogo
    {
    param([string]$EpubPath, [string]$LogoPath)
    $extension = [IO.Path]::GetExtension($LogoPath).ToLowerInvariant() -replace '^\.jpeg$', '.jpg'
    $mediaType = If ($extension -eq '.png') { 'image/png' } Else { 'image/jpeg' }
    $zip = [IO.Compression.ZipFile]::Open($EpubPath, [IO.Compression.ZipArchiveMode]::Update)
    try
        {
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $LogoPath, "EPUB/media/publisher-logo$extension")
        $entry = $zip.GetEntry('EPUB/content.opf')
        $stream = $entry.Open()
        try
            {
            $reader = [IO.StreamReader]::new($stream, [Text.UTF8Encoding]::new($false), $false, 4096, $true)
            $opf = $reader.ReadToEnd()
            $reader.Dispose()
            $opf = $opf.Replace('</manifest>', "  <item id=`"publisher-logo`" href=`"media/publisher-logo$extension`" media-type=`"$mediaType`" />`n  </manifest>")
            $stream.SetLength(0)
            $bytes = [Text.UTF8Encoding]::new($false).GetBytes($opf)
            $stream.Write($bytes, 0, $bytes.Length)
            }
        finally
            { $stream.Dispose() }
        }
    finally
        { $zip.Dispose() }
    }

# Adds an HTML drop cap and small caps to the first word after '$Prefix' (a regex with one group, by default a top-level heading).
function Add-EpubDropCap
    {
    param([string]$Content, [string]$Prefix = $dropCapPrefix)
    return $Content -replace "$Prefix([$sq1'`"$q1$gm1 ]?[A-Z$agrave-$oumlauts$ostroke-$yacute])([\w'$sq2]*[\s,])",
                             '$1<span class="drop-caps">$2</span><span class="small-caps">$3</span>'
    }

# Returns a number as a Roman numeral
function ConvertTo-Roman
    {
    param([int]$Number)
    $roman = ''
    foreach ($numeral in @(@(1000, 'M'), @(900, 'CM'), @(500, 'D'), @(400, 'CD'), @(100, 'C'), @(90, 'XC'),
                           @(50, 'L'), @(40, 'XL'), @(10, 'X'), @(9, 'IX'), @(5, 'V'), @(4, 'IV'), @(1, 'I')))
        {
        while ($Number -ge $numeral[0])
            {
            $roman += $numeral[1]
            $Number -= $numeral[0]
            }
        }
    return $roman
    }

# Prints a warning in the "<path>(<line>): warning: <message>" format that the
# "Build Book" task's problem matcher recognizes, so that it appears in VS Code's Problems pane.
# (A plain Write-Warning renders as "WARNING: ..." with no file or line, which the matcher can't parse.)
function Write-Problem
    {
    param(
        [string]$File,   # the file the warning applies to (absolute, or relative to the workspace folder)
        [string]$Message,
        [int]$Line = 1
        )
    Write-Output "$File($Line): warning: $Message"
    }

# Returns the value (and line number) of a top-level key in a config.yml (or $null if missing/empty)
function Get-ConfigValue
    {
    param([string[]]$Lines, [string]$Key)
    for ($i = 0; $i -lt $Lines.Count; $i++)
        {
        if ($Lines[$i] -match "^$([regex]::Escape($Key)):[ ]*(.*?)[ ]*$")
            {
            $value = $Matches[1] -replace '^["'']|["'']$', ''
            if ($value.Length -gt 0)
                { return [pscustomobject]@{ Value = $value; Line = $i + 1 } }
            return $null
            }
        }
    return $null
    }

# Returns the images (and their keys and line numbers) of the entries in config.yml's maps list
function Get-ConfigMaps
    {
    param([string[]]$Lines)
    $start = [array]::FindIndex([string[]]$Lines, [Predicate[string]] { param($line) $line -match '^maps:' })
    if ($start -lt 0)
        { return }
    for ($i = $start + 1; $i -lt $Lines.Count; $i++)
        {
        # the list ends at the next top-level key
        if ($Lines[$i] -match '^\S')
            { break }
        if ($Lines[$i] -match '^\s+(-\s+)?(image(-epub)?):[ ]*(.*?)[ ]*$')
            { [pscustomobject]@{ Key = $Matches[2]; Value = $Matches[4] -replace '^["'']|["'']$', ''; Line = $i + 1 } }
        }
    }

# Returns the entries (label and link) in config.yml's author-links list
function Get-ConfigAuthorLinks
    {
    param([string[]]$Lines)
    $start = [array]::FindIndex([string[]]$Lines, [Predicate[string]] { param($line) $line -match '^author-links:' })
    if ($start -lt 0)
        { return }
    $entry = $null
    for ($i = $start + 1; $i -lt $Lines.Count; $i++)
        {
        # the list ends at the next top-level key
        if ($Lines[$i] -match '^\S')
            { break }
        if ($Lines[$i] -match '^\s+(-\s+)?(label|link):[ ]*(.*?)[ ]*$')
            {
            if ($Matches[1] -or -not $entry)
                {
                if ($entry)
                    { $entry }
                $entry = [pscustomobject]@{ Label = ''; Link = '' }
                }
            $value = $Matches[3] -replace '^["'']|["'']$', ''
            if ($Matches[2] -eq 'label')
                { $entry.Label = $value }
            else
                { $entry.Link = $value }
            }
        }
    if ($entry)
        { $entry }
    }

# Returns the links under the author biography: the website first, then the author-links list.
# Each also has its address without "https://" and "www." and the Font Awesome icon that print shows beside it.
function Get-BioLinks
    {
    param([string[]]$Lines)
    if (-not (Get-ConfigValue $Lines 'author-bio'))
        { return }
    $links = @()
    $website = (Get-ConfigValue $Lines 'website').Value
    if ($website)
        {
        $websiteHeader = (Get-ConfigValue $Lines 'website-header').Value
        $links += [pscustomobject]@{ Label = $(If ($websiteHeader) { $websiteHeader } Else { 'Website' }); Link = $website; Icon = 'globe' }
        }
    foreach ($authorLink in @(Get-ConfigAuthorLinks $Lines))
        {
        if ($authorLink.Label -and $authorLink.Link -and $authorLink.Link -ne $website)
            { $links += [pscustomobject]@{ Label = $authorLink.Label; Link = $authorLink.Link; Icon = '' } }
        }
    # the icon comes from the link's site, or else a plain link icon
    $siteIcons = [ordered]@{
        'instagram\.com' = 'instagram'; 'facebook\.com' = 'facebook'; 'tiktok\.com' = 'tiktok'; 'youtube\.com|youtu\.be' = 'youtube'
        'goodreads\.com' = 'goodreads'; 'bsky\.app|bsky\.social' = 'bluesky'; 'threads\.(net|com)' = 'threads'; '(^|[/.])(x|twitter)\.com' = 'x-twitter'
        'mastodon' = 'mastodon'; 'pinterest\.com' = 'pinterest'; 'patreon\.com' = 'patreon'; 'amazon\.' = 'amazon'
        'linkedin\.com' = 'linkedin'; 'tumblr\.com' = 'tumblr'; 'reddit\.com' = 'reddit'; 'discord\.(gg|com)' = 'discord'
        'twitch\.tv' = 'twitch'; '^mailto:|substack\.com' = 'envelope' }
    foreach ($link in $links)
        {
        if (-not $link.Icon)
            {
            $link.Icon = 'link'
            foreach ($site in $siteIcons.Keys)
                {
                if ($link.Link -match $site)
                    { $link.Icon = $siteIcons[$site]; break }
                }
            }
        $link | Add-Member Address ($link.Link -replace '^mailto:|^(https?://)?(www\.)?', '' -replace '/$', '')
        if ($link.Link -notmatch '^[a-z]+:')
            { $link.Link = "https://$($link.Link)" }
        $link
        }
    }

# A full-page illustration in a scene file: an image on a line by itself, marked with {.full-page}
# (group 1 is the image's description and group 2 is its path)
$fullPagePattern = '(?m)^[ \t]*!\[([^\]\r\n]*)\]\(([^)\s]+)\)\{[ \t]*\.full-page[ \t]*\}[ \t]*(?=\r?$)'

# A chapter subtitle or epigraph: a "::: subtitle" or "::: epigraph" block, which goes at the top of a chapter's first scene.
# Group 1 is the block's name and group 2 is its text.
$chapterBlock = ':::+[ \t]*(subtitle|epigraph)[ \t]*\r?\n([\s\S]*?)\r?\n:::+[ \t]*(?=\r?\n|$)'
# The top of a scene: its heading and the chapter blocks right after it
$chapterTopPattern = "\A(\s*#[^\r\n]*)((?:\s*$chapterBlock)+)"

# Splits a chapter's heading, subtitle, and epigraph from the rest of its first scene.
# Returns $null if the scene doesn't start with a heading followed by a subtitle or epigraph.
# The epigraph's last paragraph is its source if it starts with a dash.
function Split-ChapterTop
    {
    param([string]$Content)
    $top = [regex]::Match($Content, $chapterTopPattern)
    if (-not $top.Success)
        { return $null }
    $result = [pscustomobject]@{ Heading = $top.Groups[1].Value; Subtitle = ''; Epigraph = @(); EpigraphSource = ''; Rest = $Content.Substring($top.Length) }
    foreach ($block in [regex]::Matches($top.Groups[2].Value, $chapterBlock))
        {
        $paragraphs = @($block.Groups[2].Value.Trim() -split '(?:\r?\n){2,}' | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() })
        if ($block.Groups[1].Value -eq 'subtitle')
            { $result.Subtitle = $paragraphs -join ' ' }
        else
            {
            if ($paragraphs.Count -gt 1 -and $paragraphs[-1] -match "^(?:$([char] 0x2014)|--)\s*(.+)$")
                {
                $result.EpigraphSource = $Matches[1]
                $paragraphs = $paragraphs[0..($paragraphs.Count - 2)]
                }
            $result.Epigraph = $paragraphs
            }
        }
    return $result
    }

# A letter or note: a "::: letter" block anywhere in a scene. Group 1 is its text.
$letterPattern = '(?m)^:::+[ \t]*\{?[ \t]*\.?letter[ \t]*\}?[ \t]*\r?\n([\s\S]*?)\r?\n:::+[ \t]*$'
# A typed document, such as a telegram or report: a "::: typed" block anywhere in a scene. Group 1 is its text.
$typedPattern = $letterPattern.Replace('letter', 'typed')

# Splits a letter or typed document into its paragraphs and signature.
# Like an epigraph's source, its last paragraph is the signature if it starts with a dash (which is removed).
function Split-Letter
    {
    param([string]$Text)
    $paragraphs = @($Text.Trim() -split '(?:\r?\n){2,}' | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() })
    $signature = ''
    if ($paragraphs.Count -gt 1 -and $paragraphs[-1] -match "^(?:$([char] 0x2014)|-{2,3})\s*(.+)$")
        {
        $signature = $Matches[1]
        $paragraphs = $paragraphs[0..($paragraphs.Count - 2)]
        }
    return [pscustomobject]@{ Paragraphs = $paragraphs; Signature = $signature }
    }

# A text message conversation: a "::: texts" block, or "::: {.texts me="Name"}" to say whose phone it is.
# Group 1 is its attributes and group 2 is its text.
$textsPattern = '(?m)^:::+[ \t]*(?:\{[ \t]*\.texts([^}\r\n]*)\}|\.?texts)[ \t]*\r?\n([\s\S]*?)\r?\n:::+[ \t]*$'

# Splits a text message conversation into its messages and notes (such as times).
# Each "Name: message" line is a message, and the phone's owner (me="Name", or else the first sender) is on the right.
# Any other line is a note, centered between the messages.
function Split-Texts
    {
    param([string]$Attributes, [string]$Text)
    $owner = If ($Attributes -match 'me\s*=\s*"([^"]*)"') { $Matches[1].Trim() } Else { '' }
    $lastName = ''
    foreach ($line in ($Text -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ }))
        {
        if ($line -match '^([^:*_\[\]]{1,40}?):\s+(.+)$')
            {
            $name = $Matches[1].Trim()
            if (-not $owner)
                { $owner = $name }
            [pscustomobject]@{ Name = $name; Text = $Matches[2]; Side = $(If ($name -eq $owner) { 'r' } Else { 'l' }); NewSender = ($name -ne $lastName) }
            $lastName = $name
            }
        else
            {
            [pscustomobject]@{ Name = ''; Text = $line; Side = ''; NewSender = $false }
            $lastName = ''
            }
        }
    }

# Returns the full-page illustrations (their file, line number, and image path) in the markdown files under a folder
function Get-FullPageImages
    {
    param([string]$Folder)
    if (-not [IO.Directory]::Exists($Folder))
        { return }
    foreach ($file in Get-MarkdownFiles $Folder)
        {
        $content = [IO.File]::ReadAllText($file)
        foreach ($match in [regex]::Matches($content, $fullPagePattern))
            { [pscustomobject]@{ File = $file -replace '\\', '/'; Line = $content.Substring(0, $match.Index).Split("`n").Count; Path = $match.Groups[2].Value } }
        }
    }

# Returns what PDF/X-1a cares about in a PNG or JPEG: its Color ("gray", "rgb", or "cmyk") and whether it's transparent
# (or $null if it isn't a PNG or JPEG). Both are read from the file's header.
function Get-ImageColor
    {
    param([string]$Path)
    $bytes = [IO.File]::ReadAllBytes($Path)
    # PNG: the color type is in the header (0 gray, 2 RGB, 3 palette, 4 gray with transparency, 6 RGB with transparency),
    # and a tRNS section before the image data adds transparency to the others
    if ($bytes.Length -gt 33 -and $bytes[0] -eq 0x89 -and $bytes[1] -eq 0x50 -and $bytes[2] -eq 0x4E -and $bytes[3] -eq 0x47)
        {
        $type = $bytes[25]
        $hasTrns = $false
        $i = 8
        while ($i + 8 -le $bytes.Length)
            {
            # cast to [long] first, because shifting a byte keeps it a byte
            $length = ([long]$bytes[$i] -shl 24) -bor ([long]$bytes[$i + 1] -shl 16) -bor ([long]$bytes[$i + 2] -shl 8) -bor $bytes[$i + 3]
            $chunk = [Text.Encoding]::ASCII.GetString($bytes, $i + 4, 4)
            if ($chunk -eq 'tRNS')
                { $hasTrns = $true }
            if ($chunk -in 'IDAT', 'IEND')
                { break }
            $i += 12 + $length
            }
        return [pscustomobject]@{ Color = $(If ($type -in 0, 4) { 'gray' } Else { 'rgb' }); Transparent = ($type -in 4, 6) -or $hasTrns }
        }
    # JPEG: the frame header (markers C0 to CF, apart from C4, C8, and CC) gives the number of channels
    # (1 gray, 3 RGB, 4 CMYK), and JPEGs can't be transparent
    if ($bytes.Length -gt 4 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xD8)
        {
        $i = 2
        while ($i + 9 -lt $bytes.Length -and $bytes[$i] -eq 0xFF)
            {
            $marker = $bytes[$i + 1]
            if ($marker -eq 0xFF)
                { $i++; continue }
            if ($marker -ge 0xC0 -and $marker -le 0xCF -and $marker -notin 0xC4, 0xC8, 0xCC)
                {
                $color = @{ 1 = 'gray'; 3 = 'rgb'; 4 = 'cmyk' }[[int]$bytes[$i + 9]]
                return [pscustomobject]@{ Color = $color; Transparent = $false }
                }
            $i += 2 + ([int]$bytes[$i + 2] -shl 8) + $bytes[$i + 3]
            }
        }
    return $null
    }

# Validates an ISBN-10 or ISBN-13 check digit (hyphens and spaces are ignored)
function Test-Isbn
    {
    param([string]$Isbn, [int]$Length)
    $digits = $Isbn -replace '[\s-]', ''
    if ($Length -eq 13 -and $digits -match '^\d{13}$')
        {
        $sum = 0
        for ($i = 0; $i -lt 13; $i++)
            { $sum += [int][string]$digits[$i] * $(If ($i % 2) { 3 } Else { 1 }) }
        return ($sum % 10 -eq 0)
        }
    if ($Length -eq 10 -and $digits -match '^\d{9}[\dXx]$')
        {
        $sum = 0
        for ($i = 0; $i -lt 10; $i++)
            {
            $digit = If ($digits[$i] -in 'X', 'x') { 10 } Else { [int][string]$digits[$i] }
            $sum += $digit * (10 - $i)
            }
        return ($sum % 11 -eq 0)
        }
    return $false
    }

# Reviews a book project's structure and config.yml (e.g., that referenced files exist).
# Returns a list of issues, each with a File, Line, Severity ('error' or 'warning'), and Message.
function Test-BookProject
    {
    $issues = New-Object Collections.Generic.List[object]
    $bookPath = $bookDir -replace '\\', '/'
    $configPath = "$bookPath/config.yml"

    if (-not [IO.Directory]::Exists("$bookDir/outline"))
        {
        $issues.Add([pscustomobject]@{ File = $bookPath; Line = 1; Severity = 'error'; Message = "'outline' folder not found (this should contain the book's markdown chapters)." })
        }
    if (-not [IO.File]::Exists("$bookDir/config.yml"))
        {
        $issues.Add([pscustomobject]@{ File = $bookPath; Line = 1; Severity = 'error'; Message = "'config.yml' not found (run 'Config.ps1' to create a skeleton)." })
        return $issues
        }

    $lines = Get-Content -LiteralPath "$bookDir/config.yml"
    $buildEpub = (Get-ConfigValue $lines 'build-epub').Value -ne 'false'
    $buildPrint = (Get-ConfigValue $lines 'build-print').Value -ne 'false'

    # cover image (path is relative to the book's folder)
    $cover = Get-ConfigValue $lines 'cover-image'
    if ($buildEpub -and $cover -and -not [IO.File]::Exists("$bookDir/$($cover.Value)"))
        {
        $issues.Add([pscustomobject]@{ File = $configPath; Line = $cover.Line; Severity = 'error'; Message = "cover-image '$($cover.Value)' not found in '$bookPath'." })
        }
    # an empty cover-image is read by pandoc and errors on empty paths
    if ($buildEpub -and -not $cover)
        {
        $emptyCoverLine = [array]::FindIndex([string[]]$lines,[Predicate[string]] { param($line) $line -match '^cover-image:[ ]*(""|'''')?[ ]*$' })
        if ($emptyCoverLine -ge 0)
            {
            $issues.Add([pscustomobject]@{ File = $configPath; Line = $emptyCoverLine + 1; Severity = 'error'; Message = "cover-image is empty. Enter the path to the cover image." })
            }
        }

    # chapter heading artwork (path is relative to the book's folder)
    foreach ($chapterImageKey in 'chapter-image', 'chapter-image-epub')
        {
        $chapterImage = Get-ConfigValue $lines $chapterImageKey
        if ($chapterImage -and -not [IO.File]::Exists("$bookDir/$($chapterImage.Value)"))
            {
            $issues.Add([pscustomobject]@{ File = $configPath; Line = $chapterImage.Line; Severity = 'error'; Message = "$chapterImageKey '$($chapterImage.Value)' not found in '$bookPath'." })
            }
        }

    # publisher logo on the title page (path is relative to the book's folder)
    $publisherLogo = Get-ConfigValue $lines 'publisher-logo'
    if ($publisherLogo -and $publisherLogo.Value -notmatch '\.(png|jpe?g)$')
        {
        $issues.Add([pscustomobject]@{ File = $configPath; Line = $publisherLogo.Line; Severity = 'error'; Message = "publisher-logo '$($publisherLogo.Value)' must be a PNG or JPEG image." })
        }
    elseif ($publisherLogo -and -not [IO.File]::Exists("$bookDir/$($publisherLogo.Value)"))
        {
        $issues.Add([pscustomobject]@{ File = $configPath; Line = $publisherLogo.Line; Severity = 'error'; Message = "publisher-logo '$($publisherLogo.Value)' not found in '$bookPath'." })
        }

    # maps (paths are relative to the book's folder)
    $maps = @(Get-ConfigMaps $lines)
    foreach ($map in $maps)
        {
        # an empty image-epub uses the map's image
        if (-not $map.Value)
            {
            if ($map.Key -eq 'image')
                { $issues.Add([pscustomobject]@{ File = $configPath; Line = $map.Line; Severity = 'error'; Message = "A map's image is empty. Enter the path to the map." }) }
            }
        elseif (-not [IO.File]::Exists("$bookDir/$($map.Value)"))
            { $issues.Add([pscustomobject]@{ File = $configPath; Line = $map.Line; Severity = 'error'; Message = "map $($map.Key) '$($map.Value)' not found in '$bookPath'." }) }
        }
    # a map is printed to the edge of the page, which needs a bleed
    if ($buildPrint -and $maps.Count -and (Get-ConfigValue $lines 'bleed').Value -ne 'true')
        {
        $issues.Add([pscustomobject]@{ File = $configPath; Line = $maps[0].Line; Severity = 'error'; Message = "Maps are printed to the edge of the page, so they need 'bleed: true'." })
        }

    # full-page illustrations (paths are relative to the book's folder), which are also printed to the edge of the page
    $fullPageImages = @(Get-FullPageImages "$bookDir/outline")
    foreach ($image in $fullPageImages)
        {
        if (-not [IO.File]::Exists("$bookDir/$($image.Path)"))
            { $issues.Add([pscustomobject]@{ File = $image.File; Line = $image.Line; Severity = 'error'; Message = "Full-page illustration '$($image.Path)' not found in '$bookPath'." }) }
        }
    if ($buildPrint -and $fullPageImages.Count -and (Get-ConfigValue $lines 'bleed').Value -ne 'true')
        {
        $issues.Add([pscustomobject]@{ File = $fullPageImages[0].File; Line = $fullPageImages[0].Line; Severity = 'error'; Message = "Full-page illustrations are printed to the edge of the page, so they need 'bleed: true' in config.yml." })
        }

    # PDF/X-1a doesn't allow color (RGB) images or transparency, so the print book's images are checked when pdf-x is on
    if ($buildPrint -and (Get-ConfigValue $lines 'pdf-x').Value -eq 'true')
        {
        $printImages = @()
        if ($publisherLogo)
            { $printImages += [pscustomobject]@{ File = $configPath; Line = $publisherLogo.Line; Name = "publisher-logo '$($publisherLogo.Value)'"; Path = $publisherLogo.Value } }
        $printChapterImage = Get-ConfigValue $lines 'chapter-image'
        if ($printChapterImage -and -not (Get-ConfigValue $lines 'fancy-chapter').Value)
            { $printImages += [pscustomobject]@{ File = $configPath; Line = $printChapterImage.Line; Name = "chapter-image '$($printChapterImage.Value)'"; Path = $printChapterImage.Value } }
        foreach ($map in @($maps | Where-Object { $_.Key -eq 'image' -and $_.Value }))
            { $printImages += [pscustomobject]@{ File = $configPath; Line = $map.Line; Name = "map image '$($map.Value)'"; Path = $map.Value } }
        foreach ($image in $fullPageImages)
            { $printImages += [pscustomobject]@{ File = $image.File; Line = $image.Line; Name = "Full-page illustration '$($image.Path)'"; Path = $image.Path } }
        foreach ($image in $printImages)
            {
            if (-not [IO.File]::Exists("$bookDir/$($image.Path)"))
                { continue }
            $color = Get-ImageColor "$bookDir/$($image.Path)"
            if ($color -and $color.Color -eq 'rgb')
                { $issues.Add([pscustomobject]@{ File = $image.File; Line = $image.Line; Severity = 'warning'; Message = "$($image.Name) is a color (RGB) image, which PDF/X-1a doesn't allow. Save it as grayscale, or as a CMYK JPEG." }) }
            if ($color -and $color.Transparent)
                { $issues.Add([pscustomobject]@{ File = $image.File; Line = $image.Line; Severity = 'warning'; Message = "$($image.Name) has transparency, which PDF/X-1a doesn't allow. Put it on a white background." }) }
            }
        }

    # chapter subtitles and epigraphs only work right after the heading at the top of a chapter's first scene
    if ([IO.Directory]::Exists("$bookDir/outline"))
        {
        $sceneFiles = Get-MarkdownFiles "$bookDir/outline"
        $chapterStarts = @($sceneFiles | Group-Object { [IO.Path]::GetDirectoryName($_) } | ForEach-Object { $_.Group[0] })
        foreach ($file in $sceneFiles)
            {
            $content = [IO.File]::ReadAllText($file)
            $blocks = [regex]::Matches($content, "(?m)^$chapterBlock")
            if (-not $blocks.Count)
                { continue }
            # the build adds a heading to a chapter's first scene if it has none
            $body = $content -replace $yamlHeaderPattern, ''
            if ($chapterStarts -contains $file -and $body -notmatch '^\s*#')
                { $body = "#`n" + $body }
            $topBlockCount = [regex]::Matches([regex]::Match($body, $chapterTopPattern).Value, $chapterBlock).Count
            $displayFile = $file -replace '\\', '/'
            for ($i = $topBlockCount; $i -lt $blocks.Count; $i++)
                {
                $line = $content.Substring(0, $blocks[$i].Index).Split("`n").Count
                $message = "This $($blocks[$i].Groups[1].Value) isn't right after the heading at the top of a chapter's first scene, so it will be shown as normal text."
                $issues.Add([pscustomobject]@{ File = $displayFile; Line = $line; Severity = 'warning'; Message = $message })
                }
            }
        }

    # fonts (only validated if specified as a font file; otherwise, it is a font name installed on the system)
    if ($buildPrint)
        {
        foreach ($key in 'main-font', 'main-font-bold', 'main-font-italic', 'main-font-bold-italic', 'title-font', 'author-font')
            {
            $font = Get-ConfigValue $lines $key
            if ($font -and $font.Value -match '\.(ttf|otf)$' -and -not [IO.File]::Exists("$PSScriptRoot/Pandoc/fonts/$($font.Value)"))
                {
                $issues.Add([pscustomobject]@{ File = $configPath; Line = $font.Line; Severity = 'error'; Message = "$key '$($font.Value)' not found in 'Pandoc/fonts'." })
                }
            }
        }

    # templates
    $copyright = Get-ConfigValue $lines 'copyright-page'
    $copyrightName = If ($copyright) { $copyright.Value } Else { 'creative-commons' }
    foreach ($extension in 'tex', 'md')
        {
        if (-not [IO.File]::Exists("$PSScriptRoot/Pandoc/templates/copyright/$copyrightName.$extension"))
            {
            $issues.Add([pscustomobject]@{ File = $configPath; Line = If ($copyright) { $copyright.Line } Else { 1 }; Severity = 'error'; Message = "copyright-page template '$copyrightName.$extension' not found in 'Pandoc/templates/copyright'." })
            }
        }

    $chapterHeading = Get-ConfigValue $lines 'chapter-heading'
    $chapterHeadingName = If ($chapterHeading) { $chapterHeading.Value } Else { 'default' }
    if (-not [IO.File]::Exists("$PSScriptRoot/Pandoc/templates/chapter-heading/$chapterHeadingName.tex"))
        {
        $issues.Add([pscustomobject]@{ File = $configPath; Line = If ($chapterHeading) { $chapterHeading.Line } Else { 1 }; Severity = 'error'; Message = "chapter-heading template '$chapterHeadingName.tex' not found in 'Pandoc/templates/chapter-heading'." })
        }
    # chapter heading isn't used with fancy-chapter
    elseif (-not (Get-ConfigValue $lines 'fancy-chapter').Value)
        {
        $chapterHeadingFonts = @{ 'romance-cursive' = 'miama.otf'; scifi = 'Orbitron-Bold.ttf'; oldwest = 'ChunkFive-Regular.ttf'; fantasy = 'texgyrechorus-mediumitalic.otf' }
        if ($buildPrint -and $chapterHeadingFonts.ContainsKey($chapterHeadingName) -and -not [IO.File]::Exists("$PSScriptRoot/Pandoc/fonts/$($chapterHeadingFonts[$chapterHeadingName])"))
            {
            $issues.Add([pscustomobject]@{ File = $configPath; Line = $chapterHeading.Line; Severity = 'error'; Message = "chapter-heading '$chapterHeadingName' requires '$($chapterHeadingFonts[$chapterHeadingName])' in 'Pandoc/fonts'." })
            }
        }

    # drop caps
    $dropCap = Get-ConfigValue $lines 'drop-cap-style'
    if ($buildPrint -and $dropCap)
        {
        $dropCapFonts = @{ romance = 'texgyrechorus-mediumitalic.otf'; scifi = 'Orbitron-Bold.ttf'; oldwest = 'ChunkFive-Regular.ttf' }
        if ($dropCap.Value -notin 'default', 'romance', 'blockletter', 'scifi', 'oldwest', 'none')
            {
            $issues.Add([pscustomobject]@{ File = $configPath; Line = $dropCap.Line; Severity = 'warning'; Message = "drop-cap-style '$($dropCap.Value)' is not recognized (the default style will be used)." })
            }
        elseif ($dropCapFonts.ContainsKey($dropCap.Value) -and -not [IO.File]::Exists("$PSScriptRoot/Pandoc/fonts/$($dropCapFonts[$dropCap.Value])"))
            {
            $issues.Add([pscustomobject]@{ File = $configPath; Line = $dropCap.Line; Severity = 'error'; Message = "drop-cap-style '$($dropCap.Value)' requires '$($dropCapFonts[$dropCap.Value])' in 'Pandoc/fonts'." })
            }
        }

    # TeX engine
    $pdfEngineValue = Get-ConfigValue $lines 'pdf-engine'
    if ($buildPrint -and $pdfEngineValue -and $pdfEngineValue.Value -notin 'lualatex', 'xelatex')
        {
        $issues.Add([pscustomobject]@{ File = $configPath; Line = $pdfEngineValue.Line; Severity = 'warning'; Message = "pdf-engine '$($pdfEngineValue.Value)' is not recognized (lualatex will be used)." })
        }

    # body font size and line spacing
    foreach ($key in 'font-size', 'line-spacing')
        {
        $setting = Get-ConfigValue $lines $key
        $number = 0.0
        if ($buildPrint -and $setting -and -not ([double]::TryParse($setting.Value, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$number) -and $number -gt 0))
            {
            $issues.Add([pscustomobject]@{ File = $configPath; Line = $setting.Line; Severity = 'error'; Message = "$key '$($setting.Value)' must be a positive number, such as $(If ($key -eq 'font-size') { '12' } Else { '1.2' })." })
            }
        }

    # page number placement
    $pageNumberPosition = Get-ConfigValue $lines 'page-number-position'
    if ($buildPrint -and $pageNumberPosition -and $pageNumberPosition.Value -notin 'header', 'bottom-center', 'bottom-outer')
        {
        $issues.Add([pscustomobject]@{ File = $configPath; Line = $pageNumberPosition.Line; Severity = 'warning'; Message = "page-number-position '$($pageNumberPosition.Value)' is not recognized (page numbers will be placed in the header)." })
        }

    # running head content
    foreach ($side in @(@{ Name = 'verso'; Default = 'author' }, @{ Name = 'recto'; Default = 'title' }))
        {
        $runningHead = Get-ConfigValue $lines "running-head-$($side.Name)"
        if (-not $buildPrint -or -not $runningHead -or -not $runningHead.Value) { continue }
        if ($runningHead.Value -notin 'author', 'title', 'chapter', 'series')
            { $issues.Add([pscustomobject]@{ File = $configPath; Line = $runningHead.Line; Severity = 'warning'; Message = "running-head-$($side.Name) '$($runningHead.Value)' is not recognized (the $($side.Default) will be shown)." }) }
        elseif ($runningHead.Value -eq 'series' -and -not (Get-ConfigValue $lines 'series').Value)
            { $issues.Add([pscustomobject]@{ File = $configPath; Line = $runningHead.Line; Severity = 'warning'; Message = "running-head-$($side.Name) is 'series', but 'series' isn't set in config.yml (the author will be shown)." }) }
        }

    # ISBNs
    foreach ($format in 'paperback', 'hardcover', 'epub')
        {
        foreach ($length in 13, 10)
            {
            $key = "$format-isbn-$length"
            $isbn = Get-ConfigValue $lines $key
            if ($isbn -and -not (Test-Isbn -Isbn $isbn.Value -Length $length))
                {
                $issues.Add([pscustomobject]@{ File = $configPath; Line = $isbn.Line; Severity = 'warning'; Message = "$key '$($isbn.Value)' is not a valid ISBN-$length (check digit or length is incorrect)." })
                }
            }
        }

    return $issues
    }

# Returns the LaTeX packages (.sty files, plus any other files they need) that the print templates load for this book, along with
# the TeX Live package that provides each one. The templates are read (rather than keeping a separate list)
# so that this stays up to date when a package is added to them.
function Get-RequiredLatexPackages
    {
    param([string[]]$ConfigLines)
    $templates = @("$PSScriptRoot/Pandoc/templates/custom-print.tex")
    $fancyChapter = (Get-ConfigValue $ConfigLines 'fancy-chapter').Value
    if ($fancyChapter)
        { $packages = @('fncychap') }
    else
        {
        # the chapter heading template is only used when fancy-chapter isn't
        $packages = @()
        $chapterHeading = (Get-ConfigValue $ConfigLines 'chapter-heading').Value
        $templates += "$PSScriptRoot/Pandoc/templates/chapter-heading/$(If ($chapterHeading) { $chapterHeading } Else { 'default' }).tex"
        }

    # drop cap fonts are only loaded for their own style (so the drop-cap-style block is skipped while reading)
    $dropCapPackages = @{ blockletter = 'Romantik' }
    $dropCapStyle = (Get-ConfigValue $ConfigLines 'drop-cap-style').Value
    if ($dropCapStyle -and $dropCapPackages.ContainsKey($dropCapStyle))
        { $packages += $dropCapPackages[$dropCapStyle] }

    # the PDF/X packages are only loaded when pdf-x is true, the chapter image package when chapter-image is set,
    # and the page image packages when there are maps or full-page illustrations (so their blocks are skipped while reading otherwise)
    $skippedBlocks = @('drop-cap-style')
    if ((Get-ConfigValue $ConfigLines 'pdf-x').Value -ne 'true')
        { $skippedBlocks += 'pdf-x' }
    if (-not (Get-ConfigValue $ConfigLines 'chapter-image').Value)
        { $skippedBlocks += 'chapter-image' }
    if (-not @(Get-ConfigMaps $ConfigLines).Count -and -not @(Get-FullPageImages "$bookDir/outline").Count)
        { $skippedBlocks += 'page-images' }
    $skippedBlocks = $skippedBlocks -join '|'

    foreach ($template in $templates)
        {
        if (-not [IO.File]::Exists($template))
            { continue } # reported by the project review
        $inSkippedBlock = $false
        foreach ($line in [IO.File]::ReadAllLines($template))
            {
            $line = $line -replace '(?<!\\)%.*$', '' # remove comments
            if ($line -match "^\s*\`$if\(($skippedBlocks)\)\`$")
                { $inSkippedBlock = $true; continue }
            if ($inSkippedBlock)
                {
                if ($line -match '^\s*\$endif\$')
                    { $inSkippedBlock = $false }
                continue
                }
            foreach ($match in [regex]::Matches($line, '\\usepackage(\[[^\]]*\])?\{([^}]+)\}'))
                {
                # a package loaded with a template variable, like fncychap, is handled above
                if ($match.Value -match '\$')
                    { continue }
                $packages += $match.Groups[2].Value.Split(',') | % { $_.Trim() } | Where-Object { $_ }
                }
            }
        }

    # TeX Live packages that are named differently from their .sty file
    $tlPackageNames = @{ Romantik = 'cfr-initials'; calligra = 'fundus-calligra'; longtable = 'tools'; afterpage = 'tools' }
    # files that a package needs from a different TeX Live package
    # (e.g., Romantik.sty is only a wrapper, the font itself comes from initials)
    $extraFiles = @{
        Romantik = [pscustomobject]@{ Sty = 'Romantik.fd'; TlPackage = 'initials' }
        calligra = [pscustomobject]@{ Sty = 'callig15.mf'; TlPackage = 'calligra' }
        pgfornament = [pscustomobject]@{ Sty = 'pgfopts.sty'; TlPackage = 'pgfopts' }
        pdfx = @([pscustomobject]@{ Sty = 'colorprofiles.tex'; TlPackage = 'colorprofiles' },
                 [pscustomobject]@{ Sty = 'xmpincl.sty'; TlPackage = 'xmpincl' })
        }
    # babel is loaded with a template variable, so it's skipped above
    $packages += 'babel'
    return $packages | Select-Object -Unique | ForEach-Object {
        [pscustomobject]@{ Sty = "$_.sty"; TlPackage = If ($tlPackageNames.ContainsKey($_)) { $tlPackageNames[$_] } Else { $_ } }
        if ($extraFiles.ContainsKey($_))
            { $extraFiles[$_] }
        }
    }

# the TeX engine for the print PDF (lualatex unless pdf-engine is xelatex)
$pdfEngine = 'lualatex'
if (Test-Path -LiteralPath "$bookDir/config.yml")
    {
    $engineSetting = (Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'pdf-engine').Value
    if ($engineSetting -eq 'xelatex')
        { $pdfEngine = 'xelatex' }
    }

# make sure the required tools are available before touching anything (e.g., previous output)
$missingTools = @()
if (-not (Get-Command pandoc -ErrorAction SilentlyContinue))
    { $missingTools += "pandoc (https://pandoc.org/installing.html)" }
if (-not (Get-Command $pdfEngine -ErrorAction SilentlyContinue))
    { $missingTools += "$pdfEngine (install TeX Live, MiKTeX, or MacTeX)" }
if ($missingTools.Count)
    {
    Write-Host -ForegroundColor Red "Required tool(s) not found on PATH:"
    $missingTools | ForEach-Object { Write-Host -ForegroundColor Red "  - $_" }
    exit 1
    }
Write-Output "Using $(pandoc --version | Select-Object -First 1)"

# review the book project before cleaning up or building anything
$projectIssues = @(Test-BookProject)
foreach ($issue in $projectIssues)
    { Write-Output "$($issue.File)($($issue.Line)): $($issue.Severity): $($issue.Message)" }
$projectErrors = @($projectIssues | Where-Object { $_.Severity -eq 'error' })
if ($projectErrors.Count)
    {
    Write-Host -ForegroundColor Red "$($projectErrors.Count) error(s) found in the book project. Please fix these and try again."
    exit 1
    }

# ensure LaTeX packages that the print templates use are installed
$configLines = Get-Content -LiteralPath "$bookDir/config.yml"
if ((Get-ConfigValue $configLines 'build-print').Value -ne 'false' -and (Get-Command kpsewhich -ErrorAction SilentlyContinue))
    {
    $requiredPackages = @(Get-RequiredLatexPackages $configLines)
    $foundStyFiles = @(& kpsewhich @($requiredPackages.Sty) 2>$null | ForEach-Object { [IO.Path]::GetFileName($_) })
    $missingPackages = @($requiredPackages | Where-Object { $foundStyFiles -notcontains $_.Sty })
    if ($missingPackages.Count)
        {
        $missingList = ($missingPackages.Sty) -join ', '
        if ((& $pdfEngine --version | Select-Object -First 1) -match 'MiKTeX')
            {
            # MiKTeX can install missing packages during the build (depending on its settings), so this isn't an error
            Write-Warning "LaTeX package(s) not installed: $missingList. If MiKTeX isn't set to install missing packages automatically, install these with MiKTeX Console."
            }
        else
            {
            Write-Host -ForegroundColor Red "LaTeX package(s) needed for the print PDF aren't installed: $missingList."
            Write-Host -ForegroundColor Red "Install them with:"
            Write-Host -ForegroundColor Red "  tlmgr install $((@($missingPackages.TlPackage) | Select-Object -Unique) -join ' ')"
            Write-Host -ForegroundColor Red "(or set 'build-print: false' in config.yml to skip the print PDF)"
            exit 1
            }
        }
    }

# clean up any output from previous run and create a fresh output folder
# (only if it was created by this script or is empty, so that a folder of the user's own isn't deleted)
if ([IO.Directory]::Exists($outputDir))
    {
    if (-not [IO.File]::Exists($outputMarker) -and @(Get-ChildItem -LiteralPath $outputDir -Force).Count -gt 0)
        {
        Write-Host -ForegroundColor Red "'$outputDir' already exists, but wasn't created by Fiction-Publisher. Please rename or remove it and try again."
        exit 1
        }
    Remove-Item -LiteralPath $outputDir -Recurse -Force
    }
[void] [IO.Directory]::CreateDirectory($outputDir)
[IO.File]::WriteAllText($outputMarker, "Created by Fiction-Publisher. This folder is deleted and recreated on each build.")

Write-Host -BackgroundColor White -ForegroundColor Black "Processing '$bookName' . . ."

# Copy chapter markdown files into temp folders to be processed
###############################################################

# copy source files into build folder and set that to the current working directory
Write-Output "Copying files..."
[void] [IO.Directory]::CreateDirectory($buildDir)
Copy-Item -LiteralPath "$bookDir/outline" -Destination "$buildDir/" -Recurse -Force
Copy-Item -Path "$PSScriptRoot/Pandoc/fonts/*.ttf" -Destination "$buildDir/" -Recurse -Force
Copy-Item -Path "$PSScriptRoot/Pandoc/fonts/*.otf" -Destination "$buildDir/" -Recurse -Force
# artwork, so that it can be referred to as images/... from the scenes and templates
if ([IO.Directory]::Exists("$bookDir/images"))
    { Copy-Item -LiteralPath "$bookDir/images" -Destination "$buildDir/" -Recurse -Force }

# get all the chapters and scenes (these should all be prefixed with numbers to control their ordering)
$mdFiles = Get-MarkdownFiles "$buildDir/outline"

# don't include files with "compile: 0" in the build
foreach ($file in $mdFiles)
    {
    $content = [IO.File]::ReadAllText($file)
    if ($content -match '\bcompile:[ ]*0[\s]+')
        {
        Write-Output "Ignoring '$($file)'"
        Remove-Item -LiteralPath $file
        }
    }
$mdFiles = Get-MarkdownFiles "$buildDir/outline"

# The first file in each chapter folder starts the chapter, and the rest are scenes in it.
# This is based on order rather than names, since Manuskript pads the numbers to the number of files in the folder, such as 00- to 11-.
$firstScenes = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$mdFiles | Group-Object { [IO.Path]::GetDirectoryName($_) } | ForEach-Object { [void] $firstScenes.Add($_.Group[0]) }

# Pre-process files
###############################################################
Write-Output "Preprocessing source files..."

# Chapter (folder) names that aren't numbered (e.g., a prologue), so that they don't affect the chapter numbering.
# Semicolon-separated list (specified in metadata), defaulting to "Prologue" and "Epilogue".
$unnumberedChapters = Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'unnumbered-chapters'
$unnumberedChapters = If ($unnumberedChapters)
    { @($unnumberedChapters.Value.Split(';') | % { $_.Trim() } | Where-Object { $_.Length -gt 0 }) }
    Else { @('Prologue', 'Epilogue') }

foreach ($file in $mdFiles)
    {
    $fileInfo = New-Object System.IO.FileInfo($file)

    # remove YAML header
    $content = [IO.File]::ReadAllText($file) -replace $yamlHeaderPattern, [Environment]::NewLine

    # chapter (folder) names should begin with number and hyphen prefix to control order, so strip that off
    $ChapterName = $fileInfo.Directory.Name -replace('^[0-9]*-','') -replace('[_]', ' ')
    # a folder that is only a number (e.g., "01") has no title, so treat it as title-less
    if ($fileInfo.Directory.Name -match '^[0-9]+$')
        { $ChapterName = '' }
    $isFirstScene = $firstScenes.Contains($file)

    # if missing top-level header and file is the first scene in the chapter,
    # then add a chapter heading based on the chapter folder name
    if (-not ($content -match '^\s*#(\s|$)') -and $isFirstScene)
        {
        $content = "# $ChapterName" + [Environment]::NewLine + $content
        }

    # Mark the heading of an unnumbered chapter (e.g., a prologue) with pandoc's "{-}" attribute.
    # This prevents it from being labeled or counted as a numbered chapter, but it is still in the TOC.
    # A heading that already has attributes is left alone.
    if ($isFirstScene -and $unnumberedChapters -contains $ChapterName)
        {
        $content = $content -replace '^(\s*#[ ][^\r\n{]*?)[ ]*(\r\n|\n|\r|$)', '$1 {-}$2'
        }

    # replace single new line (between lines of text) with a blank line--this is how paragraphs are supposed to be separated
    $blankLine = [Environment]::NewLine + [Environment]::NewLine
    $content = $content -replace '([^\s])(\r\n|\n|\r)([^\s])',
                                 "`$1$blankLine`$3"

    # ALL-CAPS word followed by hyphen and a number should use a non-breaking hyphen
    $content = $content -replace '([A-Z]{2,})-([0-9]+)',
                                 '$1&#X2011;$2'
    
    [void] [IO.File]::WriteAllText($file, $content)
    }

# Check for possible formatting issues from the markdown files that author may want to fix
###############################################################
Write-Output "Reviewing formatting in source files..."
$WarningList = New-Object Collections.Generic.List[object]

# placeholders are expected while copyediting, so they are only shown in red in the output, without warnings
$copyedit = (Get-ConfigValue ([IO.File]::ReadAllLines("$bookDir/config.yml")) 'copyedit').Value -eq 'true'

# semicolon separated list of items that should be italicized (specified in metadata)
$itemsToEmphasize = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^emphasis-check:(.*)' | % {($_.matches.groups[1].Value) }
if ($itemsToEmphasize.Length -gt 0)
    {
    $itemsToEmphasize = $itemsToEmphasize.Split(';') | % { $_.Trim() } | Where-Object { $_.Length -gt 0 }
    }
# invisible characters that are often pasted in from word processors or web pages
$invisibleCharacters = [ordered]@{
    [char] 0x200B = 'zero-width space'
    [char] 0x200C = 'zero-width non-joiner'
    [char] 0x200D = 'zero-width joiner'
    [char] 0x2060 = 'word joiner'
    [char] 0xFEFF = 'byte order mark (zero-width no-break space)'
    [char] 0x00AD = 'soft hyphen'
    [char] 0x00A0 = 'non-breaking space'
    }
# verbs used in dialogue tags (used to find dialogue punctuation issues; "asked" is checked separately for missing question marks)
$speechVerbs = 'said|whispered|replied|answered|muttered|murmured|mumbled|shouted|yelled|screamed|cried|called|exclaimed|added|continued|explained|stated|declared|announced|admitted|agreed|offered|suggested|insisted|warned|snapped|growled|grumbled|sighed|laughed|chuckled|sneered|stammered|stuttered|hissed'
foreach ($file in $mdFiles)
    {
    # the pre-processed copy in the build folder is what gets built, but warnings are reported
    # against the author's original file (so that line numbers are meaningful)
    $relativePath = [IO.Path]::GetRelativePath("$buildDir/outline", $file)
    $sourceFile = Join-Path "$bookDir/outline" $relativePath
    $displayPath = $sourceFile -replace '\\', '/'

    # skip the YAML header (it isn't prose), but account for its lines when reporting line numbers
    $sourceText = [IO.File]::ReadAllText($sourceFile)
    $yamlHeader = [regex]::Match($sourceText, $yamlHeaderPattern)
    $content = $sourceText.Substring($yamlHeader.Length)
    $lineOffset = [regex]::Matches($yamlHeader.Value, '\r\n|\r|\n').Count
    # where each line starts in $content (used to look up the line number of an issue)
    $lineStarts = [int[]](@(0) + @([regex]::Matches($content, '\r\n|\r|\n') | ForEach-Object { $_.Index + $_.Length }))

    # dialogue issues
    Test-FormatIssue -Pattern "([\w]+[.][`"$q2] (\w+[.] )?([\w-]+) ($speechVerbs)\b)" `
                     -Message "period used at end of dialogue (`"{0}`"). Did you intend to use a comma?"
    Test-FormatIssue -Pattern "(\w+[`"$q2] (\w+[.] )?[\w-]+ ($speechVerbs)\b)" `
                     -Message "dialogue followed by a speech tag has no punctuation before the closing quote (`"{0}`"). Did you intend to use a comma?"
    # "I" and names are capitalized anyway, so only the other pronouns are checked
    Test-FormatIssue -Pattern "(\w+[,?!][`"$q2] (He|She|They|We|You|It) ($speechVerbs|asked)\b)" -CaseSensitive `
                     -Message "dialogue tag starts with a capital letter (`"{0}`"). The pronoun should be lowercase because the tag continues the sentence."
    # italics issues
    Test-FormatIssue -Pattern "([*][\w ]+['$sq2]s[*])" `
                     -Message "possessive suffix being italicized (`"{0}`"). The apostrophe and s should not be italicized with the rest of the word."
    # interrogative issues
    Test-FormatIssue -Pattern "(\w+[^?][`"$q2] (the )?\w+ (asked|queried|wondered))" `
                     -Message "question mark may be needed (`"{0}`")."
    # space issues
    Test-FormatIssue -Pattern '[ ]{2,}[^\r\n]' `
                     -Message "multiple spaces between words/sentences found. Consider changing these into single spaces."
    # a space before an ellipsis is allowed
    Test-FormatIssue -Pattern '(\w+[ ]+[,;:?!]|\w+[ ]+[.](?![.]))' `
                     -Message "space before punctuation (`"{0}`"). Consider removing the space."
    # Words must be at least two letters, so that numbers like "1,000" and abbreviations like "e.g." and "U.S." are allowed.
    # The following word is only looked ahead at so that it can be checked too, as in "Why?Because;nothing"
    Test-FormatIssue -Pattern '(?=(\w*[a-z]{2,}([,;:][A-Za-z]|[.?!][A-Z][a-z])\w*))\w*[a-z]{2,}[,;:.?!]' -CaseSensitive -ValueGroup 1 `
                     -Message "missing space after punctuation (`"{0}`")."
    Test-FormatIssue -Pattern '([^\s]+)((\r\n){3,}|\n{3,}|\r{3,})([^\s]+)' `
                     -Message "extra blank lines found (`"{0}`"). If these are intended to be scene separators, consider moving this text into another markdown file."
    # check for possible stray spaces or newlines that cause issues with paragraphs being split or joined incorrectly
    Test-FormatIssue -Pattern '([^ ]+[ ]+)(\r\n|\n|\r)([^ ]+)' `
                     -Message "line followed by spaces, then a single line break found (`"{0}`"). If this is intended to be a new paragraph, it is recommended to change this to a blank line for clarity. If this should be the same paragraph, then remove the newline."
    # quotation issues
    Test-FormatIssue -Pattern "(\w+[^,.][`"$q2][,.])" `
                     -Message "comma or period outside of quote (`"{0}`"). Should be on the inside."
    # ellipses checks
    Test-FormatIssue -Pattern "[$ellipsis]+" `
                     -Message "Unicode ellipses ($ellipsis) found. Consider changing these into three periods (...)."
    # four periods are allowed, as that is an ellipsis at the end of a sentence
    Test-FormatIssue -Pattern '((?<![.])[.]{2}(?![.])|[.]{5,}|[,]{2,}|[!]{2,}|[?]{2,})' `
                     -Message "repeated punctuation (`"{0}`"). Ellipses should be three periods; otherwise, consider using a single punctuation mark."
    # hyphen/en dash/em dash checks
    # (en and em dashes can be typed as "--" and "---", which pandoc converts, or as the actual characters)
    Test-FormatIssue -Pattern "(\w+[ ]+-[ ]+\w+|\w+[ ]+-[`"$q2])" `
                     -Message "hyphen surrounded by spaces (`"{0}`"). Did you intend to use an em dash?"
    Test-FormatIssue -Pattern "([$endash]|(?<!-)--)[`"$q2]" `
                     -Message "en dash ending a quote. Consider changing this to an em dash."
    # only letters on both sides of the dash, since an en dash is correct in ranges, e.g., "10--20" or "1990s--2000s"
    Test-FormatIssue -Pattern "(\w*[^\W\d_]([$endash]|--)[^\W\d_]\w*)" `
                     -Message "en dash between words (`"{0}`"). Did you intend to use a hyphen or an em dash?"
    Test-FormatIssue -Pattern '([0-9]+[-][0-9]+)' `
                     -Message "hyphen between numeric range (`"{0}`"). Did you intend to use an en dash?"
    # print and e-books handle their own indenting
    Test-FormatIssue -Pattern '[\t]+' `
                     -Message "tab found. Consider removing these."
    Test-FormatIssue -Pattern '[\r\n]+[ ]+(\w+)' -ValueGroup 1 -IndexGroup 1 `
                     -Message "space indenting found (`" {0}`"). Consider removing these."
    # lines that look like scene separators, but won't be converted ('scene-separator-latex/html' only replace "***")
    Test-FormatIssue -Pattern '(?m)^[ ]*([*][ ]+[*]([ ]*[*])+|#([ ]*#)*|~{3,}|-{3,}|_{3,}|={3,})[ ]*(?=\r?$)' -ValueGroup 1 -IndexGroup 1 `
                     -Message "`"{0}`" looks like a scene separator, but only `"***`" is converted into one. Consider changing this to `"***`"."
    # invisible characters (the matched text isn't shown, since it can't be seen)
    foreach ($character in $invisibleCharacters.GetEnumerator())
        {
        Test-FormatIssue -Pattern ([regex]::Escape([string]$character.Key)) `
                         -Message ("{0} (U+{1:X4}) found. This is usually pasted in from a word processor or web page; consider removing it (or replacing it with a regular space)." -f $character.Value, [int]$character.Key)
        }
    # placeholder text (e.g., "[[TK]]") that should be filled in before publishing
    if (-not $copyedit)
        {
        Test-FormatIssue -Pattern '\[\[(.*?)\]\]' `
                         -Message "placeholder text found (`"{0}`"). Replace it before publishing."
        }
    # stray period or comma around ? or !
    Test-FormatIssue -Pattern '([.,][?!]|[?!][.,]|[,][.])' `
                     -Message "stray period or comma found (`"{0}`")."
    # unbalanced double quotes (each line is a paragraph); a quote left open at the end of a paragraph
    # is fine if the next paragraph opens with a quote (i.e., the same speaker continues)
    $paragraphs = [regex]::Split($content, '\r\n|\r|\n')
    $previousLeftOpen = $false
    for ($i = 0; $i -lt $paragraphs.Count; $i++)
        {
        $paragraph = $paragraphs[$i].Trim()
        if ($paragraph.Length -eq 0)
            { continue }
        $opening = $paragraph.Split($q1).Count - 1
        $closing = $paragraph.Split($q2).Count - 1

        # find the next paragraph with text
        $nextParagraph = ''
        for ($j = $i + 1; $j -lt $paragraphs.Count -and $nextParagraph.Length -eq 0; $j++)
            { $nextParagraph = $paragraphs[$j].Trim() }

        $problem = $null
        if ($opening -gt $closing -and -not $nextParagraph.StartsWith($q1))
            { $problem = "opening quote ($q1) has no closing quote." }
        elseif ($closing -gt $opening -and -not $previousLeftOpen)
            { $problem = "closing quote ($q2) has no opening quote." }

        if ($problem)
            {
            $WarningList.Add([pscustomobject]@{ File = $displayPath; Line = 1 + $lineOffset + $i; Message = "unbalanced quotes: $problem" })
            }
        $previousLeftOpen = ($opening -gt $closing)

        # unbalanced italics/bold markers (emphasis can't continue into the next paragraph),
        # skipping scene separators, list bullets, escaped asterisks, and asterisks surrounded by spaces (these are literal)
        if ($paragraph -notmatch '^[* ]+$')
            {
            $markers = $paragraph -replace '^\*[ ]+', '' -replace '\\\*', '' -replace '(?<=\s)\*(?=\s)', ''
            $italicCount = 0
            $boldCount = 0
            foreach ($run in [regex]::Matches($markers, '\*+'))
                {
                # "*" is italic, "**" is bold, and "***" is both
                if ($run.Length -in 1, 3)
                    { $italicCount++ }
                if ($run.Length -in 2, 3)
                    { $boldCount++ }
                }
            if ($italicCount % 2 -or $boldCount % 2)
                {
                $WarningList.Add([pscustomobject]@{ File = $displayPath; Line = 1 + $lineOffset + $i; Message = "unbalanced italics/bold markers (*): the text won't be formatted as intended, and a stray asterisk may appear in the output." })
                }
            }
        }
    # check for items that should be italicized
    foreach ($item in $itemsToEmphasize)
        {
        # item is matched literally, the lookarounds act like word boundaries, but also work with items that start or end with punctuation
        Test-FormatIssue -Pattern "(?<![*\w])$([regex]::Escape($item))(?![*\w])" -CaseSensitive `
                         -Message "'$item' should be enclosed in asterisks to format as italic."
        }
    }

# Scan config.yml for placeholder text as well (e.g., in backmatter fields)
$configDisplayPath = "$bookDir/config.yml" -replace '\\', '/'
$configLines = [IO.File]::ReadAllLines("$bookDir/config.yml")
for ($i = 0; $i -lt $configLines.Count; $i++)
    {
    if (-not $copyedit -and $configLines[$i] -match '\[\[(.*?)\]\]')
        {
        $WarningList.Add([pscustomobject]@{ File = $configDisplayPath; Line = $i + 1; Message = "placeholder text found (`"$($Matches[0])`"). Replace it before publishing." })
        }
    # the numbered series fields were replaced by a list, so warn for projects that need to be upgraded
    if ($configLines[$i] -match '^(series-book[1-5]):')
        {
        $WarningList.Add([pscustomobject]@{ File = $configDisplayPath; Line = $i + 1; Message = "'$($Matches[1])' is no longer supported, so this book won't be on the series page. List the books under 'series-books' instead." })
        }
    }

# Write out any formatting warnings
# (formatted as "<path>(<line>): warning: <message>", which editors can use to link back to the source)
if ($WarningList.Count)
    {
    Write-Host -ForegroundColor Red "Formatting issues found in source files. Please review 'Fiction-Publisher-Output/$bookName Format Warnings.log'"
    $warningLines = $WarningList | Sort-Object File, Line | ForEach-Object { "$($_.File)($($_.Line)): warning: $($_.Message)" }
    $warningLines | Out-File -LiteralPath "$outputDir/$bookName Format Warnings.log"
    $warningLines | ForEach-Object { Write-Output $_ }
    }

# A top-level outline folder that holds chapter folders is a part, so a part heading file is added to the start of it.
# This is done after the review, so that a title from a folder name doesn't raise warnings.
# ("!" sorts before the number prefixes of the chapter folders.)
foreach ($partFolder in [IO.Directory]::GetDirectories("$buildDir/outline"))
    {
    $chapterFolders = @([IO.Directory]::GetDirectories($partFolder) |
        Where-Object { [IO.Directory]::GetFiles($_, "*.md", [IO.SearchOption]::AllDirectories).Count -gt 0 })
    if ($chapterFolders.Count -gt 0)
        {
        $partFolderName = Split-Path -Leaf $partFolder
        $partTitle = If ($partFolderName -match '^[0-9]+$') { '' } Else { $partFolderName -replace '^[0-9]*-','' -replace '_',' ' }
        [IO.File]::WriteAllText("$partFolder/!part.md", "# $partTitle {.part}" + [Environment]::NewLine)
        }
    }
$mdFiles = Get-MarkdownFiles "$buildDir/outline"

# escapes LaTeX special characters in text
function ConvertTo-LatexText {
    param([string]$Text)
    return [regex]::Replace($Text, '[\\{}$&#^_%~]', {
        param($c)
        switch ($c.Value) {
            '\' { '\textbackslash{}' }
            '^' { '\textasciicircum{}' }
            '~' { '\textasciitilde{}' }
            default { '\' + $c.Value }
        }
    })
}

# wraps [[...]] placeholders in red uppercase, escaping LaTeX special characters in the text
function ConvertTo-LatexPlaceholder {
    param([string]$Text)
    return [regex]::Replace($Text, '\[\[(.*?)\]\]', {
        param($m)
        '\textcolor{red}{\MakeUppercase{' + (ConvertTo-LatexText $m.Groups[1].Value) + '}}'
    })
}

# Create format-specific copies of config.yml with placeholder syntax transformed,
# so that placeholders in metadata fields (e.g., title) are converted for each output format.
# Inline values containing placeholders are rewritten as YAML double-quoted strings with
# proper escaping; other lines (including block scalars) are left untouched.
function Convert-ConfigPlaceholders {
    param([string]$Text, [string]$Format)
    $result = New-Object System.Collections.Generic.List[string]
    foreach ($line in ($Text -split "\r?\n")) {
        if ($line -match '^(\s*[\w-]+:\s*)(.*)$') {
            $prefix = $Matches[1]
            $value = $Matches[2]
            if ($value -match '\[\[(.*?)\]\]') {
                $inner = $value.Trim()
                if ($inner.StartsWith('"') -and $inner.EndsWith('"')) { $inner = $inner.Substring(1, $inner.Length - 2) }
                elseif ($inner.StartsWith("'") -and $inner.EndsWith("'")) { $inner = $inner.Substring(1, $inner.Length - 2) }
                if ($Format -eq 'print') {
                    $transformed = ConvertTo-LatexPlaceholder $inner
                } else {
                    $transformed = $inner -replace '\[\[(.*?)\]\]', '<span class=''placeholder''>$1</span>'
                }
                $escaped = $transformed -replace '\\', '\\'
                $result.Add("$prefix`"$escaped`"")
                continue
            }
        }
        $result.Add($line)
    }
    return ($result -join "`n")
}
$configSource = [IO.File]::ReadAllText("$bookDir/config.yml")
[IO.File]::WriteAllText("$buildDir/config-print.yml", (Convert-ConfigPlaceholders $configSource 'print'))
[IO.File]::WriteAllText("$buildDir/config-epub.yml", (Convert-ConfigPlaceholders $configSource 'epub'))

# source markdown files are cleaned up and reviewed, now copy to different folders to pre-process for the different output formats
Copy-Item -LiteralPath "$buildDir/outline/" -Destination "$buildDir/epub/" -Recurse -Force
$epubMdFiles = Get-MarkdownFiles "$buildDir/epub"

# Build options
$buildDraft = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^build-draft:[ ]*([\w-]*)' | % {($_.matches.groups[1].Value) }
$buildEpub = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^build-epub:[ ]*([\w-]*)' | % {($_.matches.groups[1].Value) }
$buildAmazonEpub = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^build-amazon-epub:[ ]*([\w-]*)' | % {($_.matches.groups[1].Value) }
$buildPrint = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^build-print:[ ]*([\w-]*)' | % {($_.matches.groups[1].Value) }

# Build a draft copy before doing any output-specific formatting
If ($buildDraft -ne "false")
   {
    Write-Output "Building draft copy..."
    # the draft is built before switching to the build folder, so images/... is looked up there with --resource-path
    Invoke-Pandoc --toc --resource-path="$buildDir" "$bookDir/config.yml" --reference-doc "$PSScriptRoot/Pandoc/templates/draft.docx" $mdFiles -o "$outputDir/$bookName DRAFT.docx"
    }

# copy epub cover image to build
# (passed to pandoc as an array, so that the option is left out entirely if there is no cover image)
$coverImage = (Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'cover-image').Value
$coverImageOption = @()
If (($coverImage.Length -gt 0) -and ($buildEpub -ne "false"))
    {
    $fileInfo = New-Object System.IO.FileInfo("$bookDir/$coverImage")
    Copy-Item -LiteralPath "$bookDir/$coverImage" -Destination "$buildDir/$($fileInfo.Name)"
    $coverImageOption = @("--epub-cover-image=$buildDir/$($fileInfo.Name)")
    }

# The ePub title page's publisher logo, which is added to the ePub after it's built
$publisherLogo = (Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'publisher-logo').Value
$publisherLogoOption = @()
If ($publisherLogo)
    { $publisherLogoOption = @('-V', "publisher-logo-epub=publisher-logo$([IO.Path]::GetExtension($publisherLogo).ToLowerInvariant() -replace '^\.jpeg$', '.jpg')") }

# Which letters and typed documents the book has, so that the colophon only lists their fonts when they're used
$outlineText = (@(Get-MarkdownFiles "$bookDir/outline") | ForEach-Object { [IO.File]::ReadAllText($_) }) -join "`n"
$hasLetters = [regex]::IsMatch($outlineText, $letterPattern)
$hasTyped = [regex]::IsMatch($outlineText, $typedPattern)
$blockVariables = @()
if ($hasLetters)
    { $blockVariables += @('-V', 'has-letters=true') }
if ($hasTyped)
    { $blockVariables += @('-V', 'has-typed=true') }

# Text messages are set in the book's fonts, which have no emoji
foreach ($file in Get-MarkdownFiles "$bookDir/outline")
    {
    $fileText = [IO.File]::ReadAllText($file)
    foreach ($match in [regex]::Matches($fileText, $textsPattern))
        {
        if ($match.Value -match '[\uD800-\uDBFF][\uDC00-\uDFFF]|[☀-➿]')
            { Write-Problem -File ($file -replace '\\', '/') -Line $fileText.Substring(0, $match.Index).Split("`n").Count -Message "These text messages have an emoji, which can't be shown in the print book." }
        }
    }

# The ePub's letters and typed documents use letter-font and typed-font (Special Elite by default),
# which are embedded if they're files in the fonts folder and the book has blocks that use them.
# Pandoc puts embedded fonts in the ePub's "fonts" folder, next to its "styles" folder.
$blockFontOptions = @()
$blockFontCss = @()
If ($buildEpub -ne "false")
    {
    foreach ($block in @([pscustomobject]@{ Name = 'letter'; Used = $hasLetters; Default = ''; Family = 'Letter Font'; Generic = 'cursive'; Scale = '1.2' },
                         [pscustomobject]@{ Name = 'typed'; Used = $hasTyped; Default = 'SpecialElite-Regular.ttf'; Family = 'Typed Font'; Generic = 'monospace'; Scale = '1' }))
        {
        $blockFont = (Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") "$($block.Name)-font").Value
        if (-not $blockFont)
            { $blockFont = $block.Default }
        if (-not $blockFont -or -not $block.Used)
            { continue }
        $blockFontScale = (Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") "$($block.Name)-font-scale").Value
        if ([IO.File]::Exists("$PSScriptRoot/Pandoc/fonts/$blockFont"))
            {
            $blockFontCss += "@font-face { font-family: '$($block.Family)'; src: url('../fonts/$blockFont'); }"
            $blockFontOptions += "--epub-embed-font=$PSScriptRoot/Pandoc/fonts/$blockFont"
            }
        $blockFontCss += "div.$($block.Name) { font-family: '$($block.Family)', '$([IO.Path]::GetFileNameWithoutExtension($blockFont))', $($block.Generic); font-size: $(If ($blockFontScale) { $blockFontScale } Else { $block.Scale })em; }"
        }
    if ($blockFontCss.Count)
        {
        [IO.File]::WriteAllText("$buildDir/block-fonts.css", ($blockFontCss -join "`n"))
        $blockFontOptions += "--css=$buildDir/block-fonts.css"
        }
    }

# The "dummy.txt" is just a blank input file required by pandoc when we build our template subfiles
"" | Out-File -Encoding utf8 -LiteralPath "$buildDir/dummy.txt"

# whether the TOC should be included (this isn't read from metadata for epub, so we handle that here and pass it to the command line later)
$includeToc = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^toc:[ ]*([\w-]*)' | % {($_.matches.groups[1].Value) }
$includeToc = If ($includeToc -eq "true") { @("--toc") } Else { @() }

# whether the series page should be included (based on whether series-books is in the metadata)
$hasSeriesBooks = [bool](Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^series-books:')
$includeSeriesPageEpub = If ($hasSeriesBooks) { @("$buildDir/seriespage.md") } Else { @() }
$includeSeriesPageAmazonEpub = If ($hasSeriesBooks) { @("$buildDir/amazon-seriespage.md") } Else { @() }

# build epub and print series pages (although they may not be included)
Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-epub.yml" -o "$buildDir/seriespage.md" `
       --template="$PSScriptRoot/Pandoc/templates/seriespage/seriespage.md" "$buildDir/dummy.txt"

Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-epub.yml" -o "$buildDir/amazon-seriespage.md" `
       --template="$PSScriptRoot/Pandoc/templates/seriespage/amazon-seriespage.md" "$buildDir/dummy.txt"

Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" -o "$buildDir/seriespage.tex" -t latex `
       --template="$PSScriptRoot/Pandoc/templates/seriespage/seriespage.tex" "$buildDir/dummy.txt"

# Select the copyright page template (can be customized by "copyright-page" line in metadata file)
$copyrightPage = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^copyright-page:[ ]*([\w-]*)' | % {($_.matches.groups[1].Value) }
$copyrightPage = If ($copyrightPage.Length -gt 0) { $copyrightPage } Else { "creative-commons" }

# The fiction disclaimer is shown unless "fiction-disclaimer: false" is in the metadata file
$fictionDisclaimer = Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'fiction-disclaimer'
$copyrightVariables = If ($fictionDisclaimer -and $fictionDisclaimer.Value -eq 'false') { @() } Else { @('-V', 'show-fiction-disclaimer=true') }

# Create the latex copyright file to insert into the print documents.
# Note that we are simply using the copyright template and expanding the variables from our config.yml into it.
Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" $copyrightVariables -o "$buildDir/copyright.tex" -t latex `
       --template="$PSScriptRoot/Pandoc/templates/copyright/$copyrightPage.tex" "$buildDir/dummy.txt"

# Create the copyright file to insert into the epub documents.
# Also, note that we are simply using the copyright template and expanding the variables from our config.yml into it.
Invoke-Pandoc --metadata-file "$buildDir/config-epub.yml" $copyrightVariables -o "$buildDir/copyright.md" `
       --template="$PSScriptRoot/Pandoc/templates/copyright/$copyrightPage.md" `
       "$buildDir/dummy.txt"
Copy-Item -Path "$PSScriptRoot/Pandoc/templates/copyright/ccbynasa.png" -Destination "$buildDir/ccbynasa.png"

# The quotation marks of the book's language, used on the praise and epigraph pages
# (pandoc always writes English quotation marks in ePubs, so the marks are added by the build)
function Get-QuotationMarks
    {
    param([string]$Lang)
    $nbsp = [char] 0x00A0
    $guillemets = [string][char] 0x00AB, [string][char] 0x00BB
    switch -Regex ($Lang)
        {
        '^(de-CH|de-LI)(-|$)' { return $guillemets }
        '^fr(-|$)' { return ($guillemets[0] + $nbsp), ($nbsp + $guillemets[1]) }
        '^pt-BR(-|$)' { break }
        '^(de|cs|sk|sl|bg|is|et|lt)(-|$)' { return [string][char] 0x201E, [string][char] 0x201C }
        '^(pl|ro|hu|hr)(-|$)' { return [string][char] 0x201E, [string][char] 0x201D }
        '^(es|ca|it|pt|ru|uk|be|el|nb|nn|no)(-|$)' { return $guillemets }
        '^(sv|fi)(-|$)' { return [string][char] 0x201D, [string][char] 0x201D }
        '^da(-|$)' { return $guillemets[1], $guillemets[0] }
        '^ja(-|$)' { return [string][char] 0x300C, [string][char] 0x300D }
        }
    return [string][char] 0x201C, [string][char] 0x201D
    }
$quoteOpen, $quoteClose = Get-QuotationMarks (Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'lang').Value
# Passed as variables, because metadata values are read as Markdown, which changes the marks.
# The epigraph's large mark is the opening mark without its spacing,
# and a low opening mark, like German „, is placed on the first line's baseline instead of at its top.
$quoteVariables = @('-V', "quote-open=$quoteOpen", '-V', "quote-close=$quoteClose", '-V', "quote-mark=$($quoteOpen.Trim([char] 0x00A0))")
if ($quoteOpen -eq [string][char] 0x201E)
    { $quoteVariables += @('-V', 'quote-open-low=true') }

# Create the praise page for print and epub
Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" $quoteVariables `
       -o "$buildDir/praise.tex" -t latex --template="$PSScriptRoot/Pandoc/templates/praise/praise.tex" "$buildDir/dummy.txt"
Invoke-Pandoc --wrap=none --metadata-file "$buildDir/config-epub.yml" $quoteVariables `
       -o "$buildDir/praise.md" --template="$PSScriptRoot/Pandoc/templates/praise/praise.md" "$buildDir/dummy.txt"

# Create the map pages for print and epub
Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" `
       -o "$buildDir/maps.tex" -t latex --template="$PSScriptRoot/Pandoc/templates/maps/maps.tex" "$buildDir/dummy.txt"
Invoke-Pandoc --wrap=none --metadata-file "$buildDir/config-epub.yml" `
       -o "$buildDir/maps.md" --template="$PSScriptRoot/Pandoc/templates/maps/maps.md" "$buildDir/dummy.txt"

# Create the latex half titlepage
# half titlepage doesn't really make sense because e-readers force the main title page to the front
Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" -o "$buildDir/half-titlepage.tex" -t latex `
       --template="$PSScriptRoot/Pandoc/templates/half-titlepage/half-titlepage.tex" "$buildDir/dummy.txt"

# Create the latex colophon page
# ePub doesn't use typesetting, so not built for those
Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" $blockVariables -o "$buildDir/colophon.tex" -t latex `
       --template="$PSScriptRoot/Pandoc/templates/colophon/default.tex" "$buildDir/dummy.txt"

# Create the latex chapter heading file to insert into the print documents.
# Note that we don't do this with epub because their chapter headings should be fairly standard looking.
# Select the chapter heading template (can be customized by "chapter-heading" line in metadata file)
$chapterHeading = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^chapter-heading:[ ]*([\w-]*)' | % {($_.matches.groups[1].Value) }
$chapterHeading = If ($chapterHeading.Length -gt 0) { $chapterHeading } Else { "default" }
Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" -o "$buildDir/chapter-heading.tex" -t latex `
       --template="$PSScriptRoot/Pandoc/templates/chapter-heading/$chapterHeading.tex" "$buildDir/dummy.txt"

# The links under the author biography, passed to its templates as author-link-list
$bioLinks = @(Get-BioLinks $configLines)
$bioLinksOption = @()
if ($bioLinks.Count)
    {
    # single-quoted YAML, where a quote is written twice
    $quote = { param($text) "'" + ($text -replace "'", "''") + "'" }
    $bioLinksYaml = @('author-link-list:') + @($bioLinks | ForEach-Object {
        "    - label: $(& $quote $_.Label)`n      link: $(& $quote $_.Link)`n      address: $(& $quote $_.Address)`n      icon: $(& $quote $_.Icon)" })
    [IO.File]::WriteAllText("$buildDir/bio-links.yml", ($bioLinksYaml -join "`n"))
    $bioLinksOption = @('--metadata-file', "$buildDir/bio-links.yml")
    }

# Create the author biography file to insert into the print
# TODO: need to be able to exclude this from hardcover editions via metadata because there they go on the dustjacket
Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" $bioLinksOption -o "$buildDir/bio.tex" -t latex `
       --template="$PSScriptRoot/Pandoc/templates/biography/bio.tex" "$buildDir/dummy.txt"

# Create the author biography file to insert into the epub documents
Invoke-Pandoc --metadata-file "$buildDir/config-epub.yml" $bioLinksOption -o "$buildDir/bio.md" `
       --template="$PSScriptRoot/Pandoc/templates/biography/bio.md" `
       "$buildDir/dummy.txt"

# Create the epigraph page for the epub (print builds it in its main template)
Invoke-Pandoc --wrap=none --metadata-file "$buildDir/config-epub.yml" $quoteVariables -o "$buildDir/epigraph.md" `
       --template="$PSScriptRoot/Pandoc/templates/epigraph/epigraph.md" "$buildDir/dummy.txt"

# Create the cast of characters page for the epub (print builds it in its main template)
Invoke-Pandoc --wrap=none --metadata-file "$buildDir/config-epub.yml" -o "$buildDir/cast.md" `
       --template="$PSScriptRoot/Pandoc/templates/cast/cast.md" "$buildDir/dummy.txt"

# Create the content note page for the epub (print builds it in its main template)
Invoke-Pandoc --wrap=none --metadata-file "$buildDir/config-epub.yml" -o "$buildDir/content-note.md" `
       --template="$PSScriptRoot/Pandoc/templates/content-note/content-note.md" "$buildDir/dummy.txt"

# Create the glossary pages for print and epub
Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" -o "$buildDir/glossary.tex" -t latex `
       --template="$PSScriptRoot/Pandoc/templates/glossary/glossary.tex" "$buildDir/dummy.txt"
Invoke-Pandoc --wrap=none --metadata-file "$buildDir/config-epub.yml" -o "$buildDir/glossary.md" `
       --template="$PSScriptRoot/Pandoc/templates/glossary/glossary.md" "$buildDir/dummy.txt"

# Create the reader call to action pages for print and the epubs, with the Amazon epub using any Amazon-specific links
Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" -o "$buildDir/call-to-action.tex" -t latex `
       --template="$PSScriptRoot/Pandoc/templates/call-to-action/call-to-action.tex" "$buildDir/dummy.txt"
Invoke-Pandoc --wrap=none --metadata-file "$buildDir/config-epub.yml" -o "$buildDir/call-to-action.md" `
       --template="$PSScriptRoot/Pandoc/templates/call-to-action/call-to-action.md" "$buildDir/dummy.txt"
Invoke-Pandoc --wrap=none --metadata-file "$buildDir/config-epub.yml" -M amazon=true -o "$buildDir/amazon-call-to-action.md" `
       --template="$PSScriptRoot/Pandoc/templates/call-to-action/call-to-action.md" "$buildDir/dummy.txt"

# Create the foreword, preface, and backmatter pages for print and epub
$dropCapStyle = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^drop-cap-style:[ ]*([\w-]*)' | % {($_.matches.groups[1].Value) }
foreach ($pageTemplate in @('foreword/foreword', 'preface/preface', 'backmatter/afterword', 'backmatter/acknowledgments', 'backmatter/reading-group-guide', 'backmatter/excerpt'))
    {
    $backmatterPage = Split-Path $pageTemplate -Leaf
    Invoke-Pandoc --pdf-engine=$pdfEngine --metadata-file "$buildDir/config-print.yml" -o "$buildDir/$backmatterPage.tex" -t latex `
           --template="$PSScriptRoot/Pandoc/templates/$pageTemplate.tex" "$buildDir/dummy.txt"
    # Not wrapped, so that a long heading stays on one line with its attributes
    Invoke-Pandoc --wrap=none --metadata-file "$buildDir/config-epub.yml" -o "$buildDir/$backmatterPage.md" `
           --template="$PSScriptRoot/Pandoc/templates/$pageTemplate.md" "$buildDir/dummy.txt"

    # Foreword, preface, afterword, and excerpt templates mark where a drop cap goes
    # (pandoc writes an opening double quote as `` in LaTeX, so that is removed like a quotation mark)
    $latex = [IO.File]::ReadAllText("$buildDir/$backmatterPage.tex")
    $latex = Add-PrintDropCap $latex $dropCapStyle '(%%dropcap\r?\n)(?:``?)?'
    # Acknowledgments template marks where its small-caps lead-in goes (the first four words)
    $leadIn = "([\w'$sq2]+(?:[ \r\n]+[\w'$sq2]+){0,3})"
    $latex = $latex -replace "(%%leadin\r?\n)$leadIn", '$1\textsc{\addfontfeature{LetterSpace=5}$2}'
    # Reading group guide styles the list numbers and spacing
    if ($backmatterPage -eq 'reading-group-guide')
        { $latex = $latex -replace '\\def\\labelenumi\{(.+)\}', '\def\labelenumi{\guidenumber{$1}}\guidelist' }
    [void] [IO.File]::WriteAllText("$buildDir/$backmatterPage.tex", $latex)

    $markdown = [IO.File]::ReadAllText("$buildDir/$backmatterPage.md")
    $markdown = $markdown -replace "(<!--leadin-->[\r\n]+)$leadIn", '$1<span class="small-caps">$2</span>'
    [void] [IO.File]::WriteAllText("$buildDir/$backmatterPage.md", (Add-EpubDropCap $markdown '(<!--dropcap-->[\r\n]+)'))
    }

# format for print (i.e., LaTeX) conversion
If ($buildPrint -ne "false")
    {
    Write-Output "Formatting for print..."
    foreach ($file in $mdFiles)
        {
        $fileInfo = New-Object System.IO.FileInfo($file)

        $content = [IO.File]::ReadAllText($file)

        # a part heading becomes a LaTeX part page
        if ($fileInfo.Name -eq '!part.md')
            {
            $content = $content -replace '^\s*#[ ]*(.*?)[ ]*\{\.part\}', '\part{$1}'
            [void] [IO.File]::WriteAllText($file, $content)
            continue
            }

        # replace *** with scene separator (e.g., flourishes), kept on the same page as the start of the next scene
        $sceneSeparator = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^scene-separator-latex:[ ]*(.*)' | % {($_.matches.groups[1].Value) }
        if ($sceneSeparator.Length -gt 0)
            {
            $content = $content -replace '([\r\n]+)([ ]*[*]{3,}[ ]*)',
                                     "`$1\fpscenebreakstart`n`n$sceneSeparator`n`n\fpscenebreakend"
            }

        # Add drop caps (on the first paragraph below the top-level header [i.e., chapter title])
        $content = Add-PrintDropCap $content $dropCapStyle

        # A chapter subtitle is set before the heading, which shows it under the title.
        # An epigraph goes between the heading and the text, with its source on the same line as the dash.
        $chapterTop = Split-ChapterTop $content
        if ($chapterTop)
            {
            $parts = @()
            if ($chapterTop.Subtitle)
                { $parts += '\fpsetsubtitle{' + (ConvertTo-LatexText $chapterTop.Subtitle) + '}' }
            $parts += $chapterTop.Heading.Trim()
            if ($chapterTop.Epigraph.Count)
                {
                $parts += @('\fpepigraphstart') + $chapterTop.Epigraph
                if ($chapterTop.EpigraphSource)
                    { $parts += '\fpepigraphsource ' + $chapterTop.EpigraphSource }
                $parts += '\fpepigraphend'
                }
            $content = ($parts -join $blankLine) + $chapterTop.Rest
            }

        # centered and right-aligned blocks (e.g., "::: center" or "::: {.right}")
        $content = $content -replace '(?m)^:::+[ \t]*\{?[ \t]*\.?(center|right)[ \t]*\}?[ \t]*\r?\n([\s\S]*?)\r?\n:::+[ \t]*$',
                                     "\fp`${1}start`n`n`$2`n`n\fp`${1}end"

        # letters: the greeting isn't indented, and the signature is aligned right
        $content = [regex]::Replace($content, $letterPattern, {
            param($match)
            $letter = Split-Letter $match.Groups[1].Value
            $parts = @('\fpletterstart', ('\noindent ' + $letter.Paragraphs[0])) + @($letter.Paragraphs | Select-Object -Skip 1)
            if ($letter.Signature)
                { $parts += '\fplettersignature ' + $letter.Signature }
            ($parts + '\fpletterend') -join "`n`n"
            })

        # typed documents: like a typed page, the signature stays at the left margin
        $content = [regex]::Replace($content, $typedPattern, {
            param($match)
            $typed = Split-Letter $match.Groups[1].Value
            ((@('\fptypedstart') + $typed.Paragraphs + @($typed.Signature | Where-Object { $_ })) + '\fptypedend') -join "`n`n"
            })

        # text messages: each message is a bubble, with the sender's name above it when the sender changes.
        # Like widows and orphans, a page can't break before the second message or after the second-to-last one.
        $content = [regex]::Replace($content, $textsPattern, {
            param($match)
            $items = @(Split-Texts $match.Groups[1].Value $match.Groups[2].Value)
            $messageCount = @($items | Where-Object { $_.Side }).Count
            $parts = @('\fpchatstart')
            $messagesBefore = 0
            foreach ($item in $items)
                {
                $keep = If ($parts.Count -gt 1 -and ($messagesBefore -lt 2 -or $messageCount - $messagesBefore -lt 2)) { '\fpchatnobreak' } Else { '' }
                if (-not $item.Side)
                    {
                    # the empty argument stops Pandoc from reading a note that starts with "*" as a starred command
                    $parts += "$keep\fpchatnote{}$($item.Text)\fpchatitemend"
                    continue
                    }
                if ($item.NewSender)
                    {
                    $parts += "$keep\fpchatname{$($item.Side)}$($item.Name)\fpchatitemend"
                    $keep = ''
                    }
                $parts += "$keep\fpchatbubble{$($item.Side)}$($item.Text)\fpchatitemend"
                $messagesBefore++
                }
            ($parts + '\fpchatend') -join "`n`n"
            })

        # CriticMarkup
        # (deleted text can contain dashes, so match up to the first closing "--}")
        $content = $content -replace '({--)([\s\S]*?)(--})', '\st{$2}' # deletion
        $content = $content -replace '({[+]{2})([^+]*)([+]{2}})', '\underline{$2}' # addition
        $content = $content -replace '({>>)([^<]*)(<<})', '\marginpar{$2}' # comment
        $content = $content -replace '({==)([^=]*)(==})', '\hl{$2}' # highlight
        $content = $content -replace '({~~)([^~]*)(~>)([^}]*)(~~})', '\st{$2}\underline{$4}' # change
        # placeholder text: render in red so it stands out in the print output
        $content = ConvertTo-LatexPlaceholder $content

        # full-page illustrations go on a page of their own
        $content = $content -replace $fullPagePattern, '\fpfullpage{$2}'

        # files after the first in a chapter are new scenes, so unindent their first paragraph
        if (-not $firstScenes.Contains($file))
            {
            # unless the file starts with a heading, which shouldn't be prefixed (full-page illustrations before the paragraph are skipped)
            $content = $content -replace '^(\s*(?:\\fpfullpage\{[^}\r\n]*\}\s*)*)([^#\s])', '$1\noindent $2'
            }

        [void] [IO.File]::WriteAllText($file, $content)
        }

    # transform placeholders in any generated LaTeX files (copyright, bio, series page, backmatter, etc.)
    foreach ($texFile in [IO.Directory]::GetFiles($buildDir, "*.tex", [IO.SearchOption]::AllDirectories))
        {
        $texContent = [IO.File]::ReadAllText($texFile)
        $texContent = ConvertTo-LatexPlaceholder $texContent
        [void] [IO.File]::WriteAllText($texFile, $texContent)
        }
    }

# format for epub (i.e., html) conversion
If ($buildEpub -ne "false")
    {
    Write-Output "Formatting for epub..."
    $epubChapterNumber = 0
    $chapterName = Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'chapter-name'
    $chapterName = If ($chapterName) { $chapterName.Value } Else { 'Chapter' }
    if ((Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'hide-chapter-name').Value -eq 'true')
        { $chapterName = '' }
    $partNumber = 0
    $partName = Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'part-name'
    $partName = If ($partName) { $partName.Value } Else { 'Part' }
    # the ePub can have its own chapter image (e.g., with transparency); otherwise, use the print one
    $chapterImage = (Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'chapter-image-epub').Value
    if (-not $chapterImage)
        { $chapterImage = (Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'chapter-image').Value }
    if ($chapterImage)
        {
        $chapterImageWidth = (Get-ConfigValue (Get-Content -LiteralPath "$bookDir/config.yml") 'chapter-image-width').Value
        $chapterImage = "![]($chapterImage){.chapter-image width=$(If ($chapterImageWidth) { $chapterImageWidth } Else { '1.5in' })}"
        }
    foreach ($file in $epubMdFiles)
        {
        $content = [IO.File]::ReadAllText($file)
        $fileInfo = New-Object System.IO.FileInfo($file)

        # a part heading shows "Part I" above the part's title, and isn't counted as a chapter
        if ($fileInfo.Name -eq '!part.md')
            {
            $partNumber++
            $partLabel = "$partName $(ConvertTo-Roman $partNumber)"
            $content = $content -replace '^\s*#[ ]*(.*?)[ ]*\{\.part\}', "# [$partLabel]{.kicker} `$1 {.part epub:type=part}"
            [void] [IO.File]::WriteAllText($file, $content)
            continue
            }

        # A chapter with no title (e.g., "# " or folder named "01-") should
        # still show a heading in the epub, so inject "Chapter N" here. (Print uses the
        # LaTeX "Chapter N" label instead, so its heading is left empty.)
        $firstNonEmptyLine = ($content -split '\r\n|\r|\n' | Where-Object { $_.Trim().Length -gt 0 } | Select-Object -First 1)
        if ($firstNonEmptyLine -match '^#(\s|$)')
            {
            $chapterFolderName = $fileInfo.Directory.Name -replace '^[0-9]*-','' -replace '_',' '
            $isUnnumberedEpubChapter = ($unnumberedChapters -contains $chapterFolderName) -or ($firstNonEmptyLine -match '\{-\}')
            if (-not $isUnnumberedEpubChapter)
                { $epubChapterNumber++ }
            if ((-not $isUnnumberedEpubChapter) -and ($firstNonEmptyLine -match '^#[ \t]*(\{[^}]*\})?[ \t]*$'))
                {
                $chapterLabel = "$chapterName $epubChapterNumber".Trim()
                $emptyHeadingRegex = [regex]::new('^(\s*)#[ \t]*(\{[^}]*\})?[ \t]*(?=\r?$)', [Text.RegularExpressions.RegexOptions]::Multiline)
                $content = $emptyHeadingRegex.Replace($content, ('$1# ' + $chapterLabel), 1)
                }

            # artwork above the chapter heading (inside the heading, so that it stays on the chapter's page)
            if ($chapterImage)
                {
                $headingRegex = [regex]::new('^(\s*)#[ \t]*', [Text.RegularExpressions.RegexOptions]::Multiline)
                $content = $headingRegex.Replace($content, ('$1# ' + $chapterImage.Replace('$', '$$') + ' '), 1)
                }
            }

        # letters: the signature gets its own block, so that it can be aligned right
        $content = [regex]::Replace($content, $letterPattern, {
            param($match)
            $letter = Split-Letter $match.Groups[1].Value
            $parts = @(':::: letter') + $letter.Paragraphs
            if ($letter.Signature)
                { $parts += "::: letter-signature`n$($letter.Signature)`n:::" }
            ($parts + '::::') -join "`n`n"
            })

        # typed documents: the signature is an ordinary paragraph, without its dash
        $content = [regex]::Replace($content, $typedPattern, {
            param($match)
            $typed = Split-Letter $match.Groups[1].Value
            ((@('::: typed') + $typed.Paragraphs + @($typed.Signature | Where-Object { $_ })) + ':::') -join "`n`n"
            })

        # text messages: each message is a bubble, with the sender's name above it when the sender changes
        $content = [regex]::Replace($content, $textsPattern, {
            param($match)
            $parts = @(':::: texts')
            foreach ($item in Split-Texts $match.Groups[1].Value $match.Groups[2].Value)
                {
                if (-not $item.Side)
                    {
                    $parts += "::: text-note`n$($item.Text)`n:::"
                    continue
                    }
                $owner = If ($item.Side -eq 'r') { ' .text-me' } Else { '' }
                if ($item.NewSender)
                    { $parts += "::: {.text-name$owner}`n$($item.Name)`n:::" }
                $parts += "::: {.text-message$owner}`n$($item.Text)`n:::"
                }
            ($parts + '::::') -join "`n`n"
            })

        # replace *** with scene separator (e.g., flourishes)
        $sceneSeparator = Get-Content -LiteralPath "$bookDir/config.yml" | Select-String -Pattern '^scene-separator-html:[ ]*(.*)' | % {($_.matches.groups[1].Value) }
        if ($sceneSeparator.Length -gt 0)
            {
            $content = $content -replace '([\r\n]+)([ ]*[*]{3,}[ ]*)',
                                     "`$1$sceneSeparator"
            }

        # Add drop caps (on the first paragraph below the top-level header [i.e., chapter title])
        $content = Add-EpubDropCap $content

        # a chapter subtitle and epigraph follow the heading, styled for the chapter's opening
        $chapterTop = Split-ChapterTop $content
        if ($chapterTop)
            {
            $parts = @($chapterTop.Heading.Trim())
            if ($chapterTop.Subtitle)
                { $parts += "::: chapter-subtitle$blankLine$($chapterTop.Subtitle)$blankLine:::" }
            if ($chapterTop.Epigraph.Count)
                {
                $epigraph = $chapterTop.Epigraph -join $blankLine
                if ($chapterTop.EpigraphSource)
                    { $epigraph += "$blankLine::: chapter-epigraph-source$blankLine$([char] 0x2014)$($chapterTop.EpigraphSource)$blankLine:::" }
                $parts += ":::: chapter-epigraph$blankLine$epigraph$blankLine::::"
                }
            $content = ($parts -join $blankLine) + $chapterTop.Rest
            }

        # full-page illustrations go on a screen of their own
        # (the description is moved to the alt attribute, so that the image isn't made a figure with the description as its caption)
        $content = [regex]::Replace($content, $fullPagePattern, {
            param($m)
            "`n::: full-page`n![]($($m.Groups[2].Value)){alt=`"$($m.Groups[1].Value -replace '["\\]', '\$0')`"}`n:::`n"
            })

        # CriticMarkup
        $content = $content -replace '({--)([\s\S]*?)(--})', '<del>$2</del>' # deletion
        $content = $content -replace '({[+]{2})([^+]*)([+]{2}})', '<ins>$2</ins>' # addition
        $content = $content -replace '({>>)([^<]*)(<<})', '<aside><mark>$2</mark></aside>' # comment
        $content = $content -replace '({==)([^=]*)(==})', '<mark>$2</mark>' # highlight
        $content = $content -replace '({~~)([^~]*)(~>)([^}]*)(~~})', '<del>$2</del><ins>$4</ins>' # change
        # placeholder text: render in a distinct color so it stands out in the ePub output
        $content = $content -replace '\[\[(.*?)\]\]', '<span class="placeholder">$1</span>'

        [void] [IO.File]::WriteAllText($file, $content)
        }

    # transform placeholders in any generated markdown files (copyright, bio, series page, backmatter, epigraph, etc.)
    foreach ($mdFile in [IO.Directory]::GetFiles($buildDir, "*.md"))
        {
        $mdContent = [IO.File]::ReadAllText($mdFile)
        $mdContent = $mdContent -replace '\[\[(.*?)\]\]', '<span class="placeholder">$1</span>'
        [void] [IO.File]::WriteAllText($mdFile, $mdContent)
        }
    }

# Build the books
###############################################################
Set-Location -LiteralPath "$buildDir/"

# epub
If ($buildEpub -ne "false")
   {
    Write-Output "Building for e-pub..."
    Invoke-Pandoc --top-level-division=chapter --metadata-file "$buildDir/config-epub.yml" `
           $includeToc --toc-depth=1 `
           --template="$PSScriptRoot/Pandoc/templates/custom-epub.html" `
           $coverImageOption $publisherLogoOption `
           --css="$PSScriptRoot/Pandoc/css/style.css" $blockFontOptions -f markdown+smart -t epub3 -o "$outputDir/$bookName.epub" `
           "$buildDir/praise.md" "$buildDir/copyright.md" $includeSeriesPageEpub "$buildDir/epigraph.md" "$buildDir/foreword.md" "$buildDir/preface.md" "$buildDir/maps.md" "$buildDir/cast.md" "$buildDir/content-note.md" `
           $epubMdFiles `
           "$buildDir/glossary.md" "$buildDir/call-to-action.md" "$buildDir/afterword.md" "$buildDir/acknowledgments.md" "$buildDir/reading-group-guide.md" `
           "$buildDir/bio.md" "$buildDir/excerpt.md"
    if ($chapterImage -and [IO.File]::Exists("$outputDir/$bookName.epub"))
        { Remove-EpubTocChapterImage "$outputDir/$bookName.epub" }
    if ($publisherLogo -and [IO.File]::Exists("$outputDir/$bookName.epub"))
        { Add-EpubPublisherLogo "$outputDir/$bookName.epub" "$bookDir/$publisherLogo" }
    }

# Amazon (KDP) epub; same as the standard epub, except for the Amazon-specific series page
If ($buildEpub -ne "false" -and $buildAmazonEpub -ne "false")
   {
    Write-Output "Building epub for Amazon KDP..."
    Invoke-Pandoc --top-level-division=chapter --metadata-file "$buildDir/config-epub.yml" `
           $includeToc --toc-depth=1 `
           --template="$PSScriptRoot/Pandoc/templates/custom-epub.html" `
           $coverImageOption $publisherLogoOption `
           --css="$PSScriptRoot/Pandoc/css/style.css" $blockFontOptions -f markdown+smart -t epub3 -o "$outputDir/$bookName-amazon.epub" `
           "$buildDir/praise.md" "$buildDir/copyright.md" $includeSeriesPageAmazonEpub "$buildDir/epigraph.md" "$buildDir/foreword.md" "$buildDir/preface.md" "$buildDir/maps.md" "$buildDir/cast.md" "$buildDir/content-note.md" `
           $epubMdFiles `
           "$buildDir/glossary.md" "$buildDir/amazon-call-to-action.md" "$buildDir/afterword.md" "$buildDir/acknowledgments.md" "$buildDir/reading-group-guide.md" `
           "$buildDir/bio.md" "$buildDir/excerpt.md"
    if ($chapterImage -and [IO.File]::Exists("$outputDir/$bookName-amazon.epub"))
        { Remove-EpubTocChapterImage "$outputDir/$bookName-amazon.epub" }
    if ($publisherLogo -and [IO.File]::Exists("$outputDir/$bookName-amazon.epub"))
        { Add-EpubPublisherLogo "$outputDir/$bookName-amazon.epub" "$bookDir/$publisherLogo" }
    }

# Optional epub validation
$epubFiles = @("$bookName.epub", "$bookName-amazon.epub") |
    ForEach-Object { Get-Item -LiteralPath "$outputDir/$_" -ErrorAction SilentlyContinue }
if ($epubFiles)
    {
    $epubcheck = Get-Command epubcheck -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $epubcheck)
        {
        Write-Output "epubcheck not found. Skipping epub validation."
        }
    else
        {
        foreach ($epubFile in $epubFiles)
            {
            Write-Output "Validating '$($epubFile.Name)'..."
            & $epubcheck.Source $epubFile.FullName
            if ($LASTEXITCODE -ne 0)
                { Write-Problem -File $epubFile.FullName -Message "epubcheck found problems in '$($epubFile.Name)'." }
            }
        }
    }

# Print publication output
If ($buildPrint -ne "false")
    {
    Write-Output "Building for print..."
    # XeLaTeX writes PDF 1.3 (for PDF/X-1a) through its output driver, while LuaLaTeX sets this in the template
    $engineOptions = @()
    if ($pdfEngine -eq 'xelatex')
        { $engineOptions = @('--pdf-engine-opt=-output-driver=xdvipdfmx -V 3 -z 0') }
    # maps and full-page illustrations share the template's page image code
    if (@(Get-ConfigMaps $configLines).Count -or @(Get-FullPageImages "$bookDir/outline").Count)
        { $engineOptions += @('-V', 'page-images=true') }
    Invoke-Pandoc --top-level-division=chapter --template="$PSScriptRoot/Pandoc/templates/custom-print.tex" --pdf-engine=$pdfEngine $engineOptions `
           --metadata-file "$buildDir/config-print.yml" $quoteVariables `
           -f markdown+smart $mdFiles -o "$outputDir/$bookName-print.pdf"

    # Optional print checks (requires Ghostscript, skipped if not installed)
    $ghostscript = Get-Command gs, gswin64c, gswin32c -ErrorAction SilentlyContinue | Select-Object -First 1
    If ($null -eq $ghostscript)
        {
        Write-Output "Ghostscript not found. Skipping print PDF checks."
        }
    Else
        {
        $printPdf = "$outputDir/$bookName-print.pdf"

        # Printers need an even page count (a sheet has two sides)
        # (the path is inside a PostScript string, where '\' is an escape character and parentheses delimit the string,
        #  so use forward slashes and escape any parentheses)
        $psPrintPdf = ($printPdf -replace '\\', '/') -replace '([()])', '\$1'
        $pageCount = & $ghostscript.Source -q -dNODISPLAY -dNOSAFER -dBATCH -dNOPAUSE -c "($psPrintPdf) (r) file runpdfbegin pdfpagecount = quit" 2>&1
        If ($pageCount -match '^\d+$')
            {
            If ([int]$pageCount % 2 -ne 0)
                {
                Write-Problem -File $printPdf -Message "'$bookName-print.pdf' has an odd number of pages ($pageCount). Most printers require an even page count."
                }
            }
        Else
            {
            Write-Problem -File $printPdf -Message "Unable to determine the page count of '$bookName-print.pdf' with Ghostscript."
            }

        # Printers require all fonts to be embedded
        $pdfInfo = & $ghostscript.Source -q -dNODISPLAY -dNOSAFER -dBATCH -dNOPAUSE -dPDFINFO $printPdf 2>&1
        $unembeddedFonts = $pdfInfo | Where-Object { $_ -match 'Font' -and $_ -match 'not embedded' }
        If ($unembeddedFonts)
            {
            Write-Problem -File $printPdf -Message "'$bookName-print.pdf' contains fonts that are not embedded: $(($unembeddedFonts | ForEach-Object { $_.ToString().Trim() }) -join '; ')"
            }
        }
    }

# clean up
###############################################################
Set-Location "$PSScriptRoot"

Remove-Item -LiteralPath $buildDir -Recurse -Force

# the build succeeded, but pandoc may have reported warnings (e.g., characters missing from a font)
if ([IO.File]::Exists($buildLog))
    {
    Write-Host -ForegroundColor Yellow "pandoc reported warnings while building. Please review 'Fiction-Publisher-Output/$bookName Build Errors.log'."
    }
