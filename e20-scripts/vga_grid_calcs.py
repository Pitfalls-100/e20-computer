#!/usr/bin/env python3

# Another simple python script that I used in this project
# to calculate the glyph positions for the E20 computer's
# static frames (not just because I'm lazy, but also
# because manually writing out each frame is terribly inefficient)

# A (somewhat) complex alignment function that formats user
# defined text into lines that fit within the 80 column limit
# of the E20's VGA display (handles warparound cases as well)
def format_str(txt: str) -> list:
    formatted_input = []
    display_line = ""
    ch_ind = 0
    while (ch_ind < len(txt)):
        # Just like in the Verilog implemenation, the newline
        # character (ASCII encoding) will not be added to the
        # character buffer
        if (txt[ch_ind]=='\n'):
            row = int(input(f"In which row should '{display_line}' go: "))
            formatted_input.append((display_line, row))
            display_line = ""
            ch_ind += 1
        
        # This conditional controls additional line separation
        # logic that is meant to determine if a word is
        # truncated when it reaches the VGA grid boundary
        # and prevent it
        elif (len(display_line) == 80):
            if (txt[ch_ind] != " "):
                last_space_pos = None
                for i in range(len(display_line) - 1, -1, -1):
                    if (display_line[i] == " "):
                        last_space_pos = i
                        break

                # Realistically it shouldn't be, but it never hurts
                # to check
                if (last_space_pos is not None):
                    trucnated_txt = display_line[last_space_pos + 1:]
                    display_line = display_line[:last_space_pos]
                    row = int(input(f"In which row should '{display_line}' go: "))
                    formatted_input.append((display_line, row))
                    display_line = trucnated_txt

                else:
                    row = int(input(f"In which row should '{display_line}' go: "))
                    formatted_input.append((display_line, row))
                    display_line = ""

            else:
                row = int(input(f"In which row should '{display_line}' go: "))
                formatted_input.append((display_line, row))
                display_line = ""
                ch_ind += 1
                
        else:
            display_line += txt[ch_ind]
            ch_ind += 1

    if (display_line != ""):
        row = int(input(f"In which row should '{display_line}' go: "))
        formatted_input.append((display_line, row))
    
    return formatted_input

# A (rather) simple alignment function that just calculates
# the number of needed leading whitespaces needed to
# horizontally align the text for given a VGA row line
def h_center(formatted_txt: list) -> list:
    leading_whitespaces = []
    for line in formatted_txt:
        padding = (80 - len(line[0])) // 2
        leading_whitespaces.append(padding)
    return leading_whitespaces

def calculate_grid_offsets(formatted_txt: list,
                           whitespace_padding: list) -> list:
    linear_start_coordinates_per_row = []
    # len(whitespace_padding) == len(row_start) is True
    for i in range(len(formatted_txt)):
        line_offset = (formatted_txt[i][1] * 80)
        line_offset += whitespace_padding[i]
        linear_start_coordinates_per_row.append(line_offset)
    return linear_start_coordinates_per_row

def main():
    print("Start Frame Calculations...")

    start_frame_txt = "Welcome to the E20 Computer!\n"
    start_frame_txt += "(pre-Alpha ver.)"

    start_frame_txt = format_str(start_frame_txt)
    start_whitespaces = h_center(start_frame_txt)
    start_BRAM_addrs = calculate_grid_offsets(start_frame_txt,
                                            start_whitespaces)
    
    print(f"Formatted Text Info: {start_frame_txt}")
    print()
    print(f"Whitespace Padding Info: {start_whitespaces}")
    print()
    print(f"Linear BRAM Addresses: {start_BRAM_addrs}")
    
    print("-" * 80)

    print("Menu Frame Calculations...")

    menu_frame_txt = "Hello user, the sole purpose of this "
    menu_frame_txt += "computer is to encode and run valid "
    menu_frame_txt += "E20 assembly instruction code, use "
    menu_frame_txt += "the numerical keys listed below to "
    menu_frame_txt += "navigate the computer (to return to "
    menu_frame_txt += "the menu press the Esc key...)\n"
    menu_frame_txt += "1: Edit source\n"

    menu_frame_txt = format_str(menu_frame_txt)
    menu_whitespaces = h_center(menu_frame_txt)
    menu_BRAM_addrs = calculate_grid_offsets(menu_frame_txt,
                                           menu_whitespaces)

    print(f"Formatted Text Info: {menu_frame_txt}")
    print()
    print(f"Whitespace Padding Info: {menu_whitespaces}")
    print()
    print(f"Linear BRAM Addresses: {menu_BRAM_addrs}")
    
    print("-" * 80)

    print("Source Frame Excluded (logic implemented in Verilog)")

    return

if (__name__ == "__main__"):
    main()