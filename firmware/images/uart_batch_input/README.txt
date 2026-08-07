Place one or more PNG/JPG/BMP/TIFF images in this directory.

The host application automatically splits any number of files into batches.
Up to four images are resident in FPGA BRAM at one time; after DONE, the same
bitstream immediately accepts the next batch without a board reset.

The current on-chip BRAM batch target preserves original dimensions up to
128x128 pixels.  Images are converted to lossless grayscale, padded only to a
multiple of 4 for the systolic array, and never resized.

Example names:
  image_001.png
  image_002.jpg
  image_003.png
