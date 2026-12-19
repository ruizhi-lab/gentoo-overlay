# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="ComfyUI nodes for the Tela engine: MiniMax-H3, Ideogram, Viggle and upscalers"
HOMEPAGE="https://github.com/MieMieeeee/ComfyUI-Mie-Tela"

# Upstream publishes no tags or releases; the plugin version comes from pyproject.toml and the
# commit is pinned in the tarball URL. The date suffix is the commit date.
EGIT_COMMIT="97679d54078c31cf658ce7b606a37abfc090b76a"
SRC_URI="https://github.com/MieMieeeee/ComfyUI-Mie-Tela/archive/${EGIT_COMMIT}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/ComfyUI-Mie-Tela-${EGIT_COMMIT}"

LICENSE="MIT"
SLOT="0"
# The plugin lives in ComfyUI, whose ebuild is ~amd64 only, and drives the CUDA-only tela.
KEYWORDS="~amd64"

# The nodes import ComfyUI itself, torch, numpy, safetensors, av and PIL, all provided by the
# ComfyUI package and its dependencies. tela is the engine they launch.
RDEPEND="
	media-gfx/comfyui
	media-video/ffmpeg
	sci-ml/tela
"

src_install() {
	local nodes_dir="/usr/lib/${PN}/custom_nodes"
	insinto "${nodes_dir}/${PN}"
	# Everything except the docs and the README screenshots in assets/, which nothing loads.
	doins -r ./*.py ./*.json ./pyproject.toml ./js ./example_workflows

	# ComfyUI reads extra_model_paths.yaml from its own directory and appends the listed folders
	# to each category's search path. The comfyui launcher passes every file in this directory
	# to --extra-model-paths-config, which is how a system-installed custom node is found.
	cat > "${T}/comfyui-mie-tela.yaml" <<-EOF || die
		comfyui-mie-tela:
		    custom_nodes: ${nodes_dir}
	EOF
	insinto /etc/comfyui/extra_model_paths.d
	doins "${T}/comfyui-mie-tela.yaml"

	dodoc README.md README_CN.md SEGMENT_API.md
	docinto "${PN}"
	dodoc "${FILESDIR}/README.gentoo"
}
