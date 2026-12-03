#!/usr/bin/env python3

# A simple python script that I used to calculate the memory
# addresses for each ASCII bitmap in font_bitmaps.mem (because
# I'm lazy)

print("Uppercase Letters: A - Z")

for i in range(ord("A"), ord("Z") + 1): # Uppercase A-Z
  print(f"{chr(i)} -> Hex Code: {hex(i)}", end=" ")
  print(f"Decimal: {i}, Addr: {hex(8 * i)}")

print("Lowercase Letters: a - z")

for i in range(ord("a"), ord("z") + 1): # Lowercase a-z
  print(f"{chr(i)} -> Hex Code: {hex(i)}", end=" ")
  print(f"Decimal: {i}, Addr: {hex(8 * i)}")

print("Digits: 0 - 9")

for i in range(ord("0"), ord("9") + 1): # Digits 0-9
  print(f"{chr(i)} -> Hex Code: {hex(i)}", end=" ")
  print(f"Decimal: {i}, Addr: {hex(8 * i)}")

print("Punctuation")

misc = [" ", "!", "?", ".", ",", "-", "+", \
        "*", "/", "=", "(", ")", "<", ">", \
        "@", "#", "$", "%", "&", "'", "\"", \
        ":", ";"] # Unknown characters are ignored

for i in misc:
  print(f"{i} -> Hex Code: {hex(ord(i))}", end=" ")
  print(f"Decimal: {ord(i)}, Addr: {hex(8 * ord(i))}")