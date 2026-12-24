locals {
  root    = abspath("${path.module}/../..")
  context = "${local.root}/src"

  # Files that src/.dockerignore lets into the build
  source_files = [
    for f in setunion(
      fileset(local.context, "{src,frontend,scripts,patches}/**"),
      fileset(local.context, "{.dockerignore,package.json,pnpm-lock.yaml,pnpm-workspace.yaml,tsconfig.json,CHANGELOG.md,LICENSE,README.md}"),
    ) : f
    if !can(regex("(^|/)(node_modules|coverage)/|^(frontend/)?(dist|build)/|(^|/)\\.env|\\.(pem|key)$", f))
  ]
  source_hash = sha1(join("\n", [for f in local.source_files : "${f} ${filesha1("${local.context}/${f}")}"]))

  # The tag changes when the source or the Dockerfile changes, so Kubernetes rolls out the new image
  images = {
    for name in ["api", "frontend"] : name => {
      dockerfile = "${local.root}/${name}/Dockerfile"
      tag        = substr(sha1("${local.source_hash} ${filesha1("${local.root}/${name}/Dockerfile")}"), 0, 12)
    }
  }
}

resource "docker_image" "app" {
  for_each = local.images

  name = "unleash-${each.key}:${each.value.tag}"

  build {
    context    = local.context
    dockerfile = each.value.dockerfile
  }
}

# The nodes do not see the images of the local Docker
resource "null_resource" "load_image" {
  for_each = local.images

  triggers = {
    image_id = docker_image.app[each.key].image_id
  }

  provisioner "local-exec" {
    command = "${local.root}/scripts/load-image.sh ${local.cluster.cluster_name} ${docker_image.app[each.key].name}"
  }
}
