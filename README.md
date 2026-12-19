# ruby-xz

## Examples

``` ruby
require 'xz'

# Compress a file
XZ.compress_file("myfile.txt", "myfile.txt.xz")
# Decompress it
XZ.decompress_file("myfile.txt.xz", "myfile.txt")

# Compress everything you get from a socket (note that there HAS to be a EOF
# sometime, otherwise this will run infinitely)
XZ.compress_stream(socket){|chunk| opened_file.write(chunk)}

# Compress a string
comp = XZ.compress("Mydata")
# Decompress it
data = XZ.decompress(comp)
```

Have a look at the XZ module's documentation for an in-depth description of what
is possible.
<!-- TODO link to such documentation -->

### Usage with the minitar gem

ruby-xz can be used together with the [minitar] library (formerly
“archive-tar-minitar”) to create XZ-compressed tarballs.
This works by employing the IO-like classes XZ::StreamReader and
XZ::StreamWriter analogous to how one would use Ruby's “zlib” library together
with “minitar”:

``` ruby
require "xz"
require "minitar"

# Create an XZ-compressed tarball
XZ::StreamWriter.open("tarball.tar.xz") do |txz|
  Minitar.pack("path/to/directory", txz)
end

# Unpack it again
XZ::StreamReader.open("tarball.tar.xz") do |txz|
  Minitar.unpack(txz, "path/to/target/directory")
end
```
