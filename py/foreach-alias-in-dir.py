import os
import subprocess

source = 'm1air'
destination_directory = '~/AppleMenuItems'
def is_alias(file_path):
    try:
        # Use xattr to check for the com.apple.alias-file attribute
        output = subprocess.check_output(['xattr', file_path])
        with open(file_path, 'rb') as f: # find corrupt alias (transferred wrong)
            content = f.read(4)
            # Check for alias signature (e.g., 'book' for alias files)
            return content == b'book'
        return b'com.apple.alias-file' in output
    except subprocess.CalledProcessError: return False

def find_alias_files(directory):
    alias_files = []
    for root, _, files in os.walk(os.path.expanduser(directory)):
        for file in files:
            if '.app' in root: continue
            file_path = os.path.join(root, file)
            if is_alias(file_path): alias_files.append(file_path)
    return alias_files

def rsync_alias_files(alias_files, destination):
    for file_path in alias_files:
        print('rsync', '-aE', f'{source}:{file_path}', os.path.dirname(file_path))
        subprocess.run(['rsync', '-aE', f'{source}:{file_path}', os.path.dirname(file_path)])


alias_files = find_alias_files(destination_directory)
print('found', alias_files)
rsync_alias_files(alias_files, destination_directory)

