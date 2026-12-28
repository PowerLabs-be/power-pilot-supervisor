#!/usr/bin/env python3
"""Print the layers of an OCI archive the way `docker image inspect` does."""

import json
import sys
import tarfile


def main(file: str) -> None:
    """Follow the index to the configuration of the only image."""
    with tarfile.open(file) as archive:

        def read(name: str) -> dict:
            return json.load(archive.extractfile(name))

        def blob(descriptor: dict) -> dict:
            return read("blobs/" + descriptor["digest"].replace(":", "/"))

        (image,) = read("index.json")["manifests"]
        config = blob(blob(image)["config"])
    print(json.dumps(config["rootfs"]["diff_ids"], separators=(",", ":")))


if __name__ == "__main__":
    main(sys.argv[1])
