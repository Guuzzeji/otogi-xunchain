"""Drive a QEMU VM through its human monitor socket: screenshots and typing.

qm.py SOCK shot FILE.png      screen to PNG
qm.py SOCK type TEXT          type TEXT (US layout), no Enter
qm.py SOCK line TEXT          type TEXT, then Enter
qm.py SOCK keys KEY...        raw sendkey names, e.g. ctrl-alt-f3 ret
qm.py SOCK hmp COMMAND...     any monitor command, prints the reply
"""
import socket, sys, time

SHIFTED = {'~': 'grave_accent', '!': '1', '@': '2', '#': '3', '$': '4', '%': '5', '^': '6', '&': '7',
           '*': '8', '(': '9', ')': '0', '_': 'minus', '+': 'equal', '{': 'bracket_left',
           '}': 'bracket_right', '|': 'backslash', ':': 'semicolon', '"': 'apostrophe', '<': 'comma',
           '>': 'dot', '?': 'slash'}
PLAIN = {' ': 'spc', '-': 'minus', '=': 'equal', '[': 'bracket_left', ']': 'bracket_right',
         '\\': 'backslash', ';': 'semicolon', "'": 'apostrophe', ',': 'comma', '.': 'dot', '/': 'slash',
         '`': 'grave_accent', '\t': 'tab', '\n': 'ret'}


def key(c):
    if c.isalpha():
        return ('shift-' if c.isupper() else '') + c.lower()
    if c.isdigit():
        return c
    if c in PLAIN:
        return PLAIN[c]
    if c in SHIFTED:
        return 'shift-' + SHIFTED[c]
    raise ValueError(f'no key for {c!r}')


def hmp(sock, cmd):
    s = socket.socket(socket.AF_UNIX)
    s.connect(sock)
    s.settimeout(2)
    def drain():
        out = b''
        try:
            while not out.endswith(b'(qemu) '):
                out += s.recv(65536)
        except socket.timeout:
            pass
        return out
    drain()  # banner
    s.sendall(cmd.encode() + b'\n')
    reply = drain().decode(errors='replace')
    s.close()
    return reply.replace('(qemu) ', '').split('\n', 1)[-1].strip()  # drop the echoed command


def main(argv):
    sock, op, *rest = argv
    if op == 'shot':
        print(hmp(sock, f'screendump {rest[0]} -f png') or rest[0])
    elif op in ('type', 'line'):
        text = ' '.join(rest) + ('\n' if op == 'line' else '')
        for c in text:
            hmp(sock, f'sendkey {key(c)}')
            time.sleep(0.02)
    elif op == 'keys':
        for k in rest:
            hmp(sock, f'sendkey {k}')
            time.sleep(0.1)
    elif op == 'hmp':
        print(hmp(sock, ' '.join(rest)))


if __name__ == '__main__':
    if len(sys.argv) < 3:
        assert key('A') == 'shift-a' and key('/') == 'slash' and key('|') == 'shift-backslash'
        print(__doc__)
    else:
        main(sys.argv[1:])
