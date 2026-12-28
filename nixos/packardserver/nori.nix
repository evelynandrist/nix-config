# Nori's web player (github.com/norifm/nori), the page at music.qwt.ch.
# nginx.nix decides what goes here and what to Navidrome on cranium.
#
# It holds no accounts and no music: people sign in with their Navidrome
# account. Jams run over Nori's own sync server, as in the phone app.
# So nothing here is kept: Docker's data on this host is gone after a reboot,
# and the image is pulled again.
#
# The images carry no version, only the commit. For a new version, take the
# commit of the release's tag, and the digest from
#   docker buildx imagetools inspect ghcr.io/norifm/nori-web:<commit>
{
  virtualisation.oci-containers.containers.nori = {
    # v1.4.0-beta.3: the web player of 1.3.7, the last stable one, has no jam
    image = "ghcr.io/norifm/nori-web:b5ba6be4b1bd9c7cd2106a468bd657843d0c81a6@sha256:14c54e4d079cbfde37c8a2d8f63b345cece6989988e6468b491a9d31d0765c39";
    ports = [ "127.0.0.1:4534:8080" ];
    environment = {
      # for the links to Navidrome's own page
      NORI_NAVIDROME_URL = "http://cranium.internal.qwt.ch:4533";
      NORI_NAVIDROME_PROXY_ALL = "true";
    };
  };
}
