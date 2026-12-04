$if(author-bio)$
# {.unlisted}

<div style="font-size: small; font-family: sans-serif;">

<p class="center top-margin">$if(author-bio-title)$$author-bio-title$$else$About the Author$endif$</p>

<div style="text-indent: 0;">$author-bio$</div>

$if(author-link-list)$
<p class="author-links">$for(author-link-list)$<a href="$author-link-list.link$">$author-link-list.label$</a>$sep$ · $endfor$</p>

$endif$
</div>
$endif$
