# version: 19 Dec 2026  (compare with copy on zone: usethis::edit_r_profile(), ~/)
# latest: https://github.com/colin-ww/dotfiles/blob/main/me/.Rprofile/zone.Rprofile

# Claude sessions/pull requests (date range if session spanned >1 day):
# 2026.dec.16 (add stricter-R options: partial-match warnings): https://claude.ai/code/session_01NMTyKjkwVTSZygzNaqx3Z7 https://github.com/colin-ww/dotfiles/pull/25
# 2026.dec.19 (Zone-only marker at the bottom; config/Rprofile link): https://claude.ai/code/session_01NMTyKjnYjP51AZnKgBP2EH https://github.com/colin-ww/dotfiles/pull/28

# Also appended to the Claude cloud env's Rprofile.site by claude-code/cloud/colin1/setup.sh,
# (only the part above the "# ---- Zone only" line at the bottom). Above it: nothing that only works in The Zone.
# Own .Rprofile only protects MY sessions. For code that others also run (pipelines),
# put the same options in a _config.R that the pipeline source()s.


## make R behave a bit stricter/less magic: encourages good coding practices and catches bugs


# additional warnings:

# Warn instead of silently partial-matching:
#   x$val will now warn instead of silently finding x$value  -- same with f(val=), attr(x, "val")
options(
  warnPartialMatchDollar = TRUE,
  warnPartialMatchArgs   = TRUE,
  warnPartialMatchAttr   = TRUE
)


# additional errors:
# (none yet. `c(TRUE, TRUE) && x` already errors by default since R 4.3)


# options(warn = 2) #	every warning becomes an error!!!
# It breaks package loading and install.packages. Use it per script or per run


# ---- Zone only: the cloud env's setup.sh stops reading here (keep this line as is) ----
# Lines that only make sense in The Zone (paths, proxies, internal pkgs) go below.
# (none yet)
