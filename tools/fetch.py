import sys
import os
import subprocess
import socket
import struct
import urllib.parse

def query_dns_a(host, dns_server='8.8.8.8'):
    packet = b'\xaa\xbb\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00'
    for part in host.split('.'):
        packet += struct.pack('B', len(part)) + part.encode()
    packet += b'\x00\x00\x01\x00\x01'
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.settimeout(5)
    sock.sendto(packet, (dns_server, 53))
    data, _ = sock.recvfrom(2048)
    
    # Parse DNS response to find A records
    # Header is 12 bytes
    idx = 12
    # Skip question section
    while idx < len(data) and data[idx] != 0:
        idx += 1 + data[idx]
    idx += 5 # skip 00 00 01 00 01
    
    # Answers
    ips = []
    while idx < len(data):
        if idx + 12 > len(data):
            break
        # name pointer (0xc0..) or label
        if (data[idx] & 0xc0) == 0xc0:
            idx += 2
        else:
            while idx < len(data) and data[idx] != 0:
                idx += 1 + data[idx]
            idx += 1
        rtype, rclass, ttl, rdlen = struct.unpack('>HHIH', data[idx:idx+10])
        idx += 10
        if rtype == 1 and rdlen == 4: # A record
            ips.append(socket.inet_ntoa(data[idx:idx+4]))
        idx += rdlen
    return ips

def download_url(url, dest_path):
    os.makedirs(os.path.dirname(os.path.abspath(dest_path)), exist_ok=True)
    parsed = urllib.parse.urlparse(url)
    host = parsed.hostname
    
    resolves = []
    # Collect hosts to resolve (including github.com, objects.githubusercontent.com, etc.)
    hosts = [host, 'github.com', 'objects.githubusercontent.com', 'github-releases.githubusercontent.com',
             'codeload.github.com', 'api.github.com', 'sourceforge.net', 'downloads.sourceforge.net',
             'netcologne.dl.sourceforge.net', 'freefr.dl.sourceforge.net', 'web.mit.edu', 'openvsp.org']
    
    for h in set(hosts):
        try:
            ips = query_dns_a(h)
            if ips:
                for ip in ips:
                    resolves.extend(['--resolve', f'{h}:443:{ip}', '--resolve', f'{h}:80:{ip}'])
        except Exception:
            pass

    cmd = ['curl.exe', '-L', '-k', '-o', dest_path] + resolves + [url]
    print(f"Downloading {url} -> {dest_path}...")
    res = subprocess.run(cmd)
    if res.returncode != 0:
        print(f"curl returned error code {res.returncode}")
        sys.exit(res.returncode)
    print(f"Successfully downloaded {dest_path} (size: {os.path.getsize(dest_path)} bytes)")

if __name__ == '__main__':
    if len(sys.argv) < 3:
        print("Usage: python fetch.py <url> <dest_path>")
        sys.exit(1)
    download_url(sys.argv[1], sys.argv[2])
