"""yt-dlp entry point for the embedded Android runtime."""

import os
import sys
import threading

import yt_dlp
from yt_dlp.downloader.fragment import FragmentFD


def main():
    directory = sys.argv[sys.argv.index('--paths') + 1]
    background = os.path.join(directory, '.prefetch')
    slots = threading.BoundedSemaphore(2)
    download = FragmentFD._download_fragment

    # The service removes the marker when this episode takes the lead.
    # Waiting workers then join in without restarting the HLS transfer.
    def download_fragment(self, *args, **kwargs):
        while os.path.isfile(background):
            if slots.acquire(timeout=0.25):
                try:
                    return download(self, *args, **kwargs)
                finally:
                    slots.release()
        return download(self, *args, **kwargs)

    FragmentFD._download_fragment = download_fragment
    yt_dlp.main()


if __name__ == '__main__':
    main()
