class Oga::XML::Lexer
  LIBOGA_ACTIONS = [
    0, 1, 0, 1, 2, 1, 3, 1, 4, 1, 5, 1, 6, 1, 7, 1,
    8, 1, 9, 1, 10, 1, 11, 1, 12, 1, 13, 1, 14, 1, 15, 1,
    16, 1, 17, 1, 18, 1, 21, 1, 22, 1, 23, 1, 24, 1, 25, 1,
    26, 1, 27, 1, 28, 1, 29, 1, 30, 1, 34, 1, 35, 1, 36, 1,
    37, 1, 38, 1, 41, 1, 43, 1, 44, 1, 45, 1, 46, 1, 47, 1,
    48, 1, 49, 1, 50, 1, 51, 1, 52, 1, 53, 1, 54, 1, 55, 1,
    56, 1, 57, 1, 58, 1, 59, 1, 60, 1, 61, 1, 62, 1, 63, 1,
    64, 1, 65, 1, 66, 1, 67, 1, 68, 1, 69, 1, 70, 1, 71, 1,
    72, 1, 73, 1, 74, 1, 75, 1, 76, 1, 77, 1, 78, 1, 79, 1,
    80, 1, 83, 1, 84, 1, 85, 1, 86, 1, 87, 1, 88, 1, 89, 1,
    90, 1, 91, 1, 92, 2, 0, 1, 2, 0, 33, 2, 0, 40, 2, 0,
    42, 2, 4, 0, 2, 4, 19, 2, 4, 20, 2, 4, 81, 2, 4, 82,
    2, 31, 0, 2, 32, 0, 2, 39, 0
  ]

  LIBOGA_KEY_OFFSETS = [
    0, 0, 4, 5, 7, 9, 11, 13, 15, 17, 21, 22, 23, 24, 25, 26,
    27, 38, 48, 49, 50, 60, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79,
    80, 81, 82, 83, 84, 96, 100, 111, 121, 133, 145, 146, 147, 148, 149, 150,
    151, 152, 153, 154, 155, 156, 157, 158, 159, 160, 182, 183, 193, 205, 217, 229,
    241, 253, 265, 277, 289, 301, 313, 326, 336, 337, 347, 358, 369, 380, 386, 387,
    392, 397, 399, 414, 415, 426, 427, 437, 448, 458, 473, 474, 484, 485, 495, 506,
    516, 517, 518, 531, 544, 545, 546, 548, 549, 550, 551, 553
  ]

  LIBOGA_TRANS_KEYS = [
    45, 68, 91, 100, 45, 79, 111, 67, 99, 84, 116, 89, 121, 80, 112, 69,
    101, 13, 32, 9, 10, 67, 68, 65, 84, 65, 91, 47, 96, 120, 0, 44,
    58, 64, 91, 94, 123, 127, 47, 96, 0, 44, 58, 64, 91, 94, 123, 127,
    62, 62, 47, 96, 0, 44, 58, 64, 91, 94, 123, 127, 47, 96, 0, 44,
    58, 64, 91, 94, 123, 127, 115, 99, 114, 105, 112, 116, 62, 115, 116, 121,
    108, 101, 62, 60, 33, 47, 63, 96, 0, 44, 58, 64, 91, 94, 123, 127,
    13, 32, 9, 10, 47, 58, 96, 0, 44, 59, 64, 91, 94, 123, 127, 47,
    96, 0, 44, 58, 64, 91, 94, 123, 127, 47, 58, 96, 109, 0, 44, 59,
    64, 91, 94, 123, 127, 47, 58, 96, 108, 0, 44, 59, 64, 91, 94, 123,
    127, 45, 45, 45, 93, 93, 93, 63, 63, 62, 39, 39, 34, 34, 93, 93,
    9, 10, 13, 32, 34, 39, 47, 62, 80, 83, 91, 96, 112, 115, 0, 44,
    58, 64, 92, 94, 123, 127, 10, 47, 96, 0, 44, 58, 64, 91, 94, 123,
    127, 47, 85, 96, 117, 0, 44, 58, 64, 91, 94, 123, 127, 47, 66, 96,
    98, 0, 44, 58, 64, 91, 94, 123, 127, 47, 76, 96, 108, 0, 44, 58,
    64, 91, 94, 123, 127, 47, 73, 96, 105, 0, 44, 58, 64, 91, 94, 123,
    127, 47, 67, 96, 99, 0, 44, 58, 64, 91, 94, 123, 127, 47, 89, 96,
    121, 0, 44, 58, 64, 91, 94, 123, 127, 47, 83, 96, 115, 0, 44, 58,
    64, 91, 94, 123, 127, 47, 84, 96, 116, 0, 44, 58, 64, 91, 94, 123,
    127, 47, 69, 96, 101, 0, 44, 58, 64, 91, 94, 123, 127, 47, 77, 96,
    109, 0, 44, 58, 64, 91, 94, 123, 127, 34, 39, 47, 63, 96, 0, 44,
    58, 64, 91, 94, 123, 127, 47, 96, 0, 44, 58, 64, 91, 94, 123, 127,
    62, 47, 96, 0, 44, 58, 64, 91, 94, 123, 127, 47, 58, 96, 0, 44,
    59, 64, 91, 94, 123, 127, 47, 62, 96, 0, 44, 58, 64, 91, 94, 123,
    127, 47, 58, 96, 0, 44, 59, 64, 91, 94, 123, 127, 13, 32, 34, 39,
    9, 10, 10, 13, 32, 62, 9, 10, 13, 32, 62, 9, 10, 34, 39, 10,
    13, 47, 60, 61, 62, 96, 0, 44, 58, 64, 91, 94, 123, 127, 10, 47,
    58, 96, 0, 44, 59, 64, 91, 94, 123, 127, 62, 47, 96, 0, 44, 58,
    64, 91, 94, 123, 127, 47, 58, 96, 0, 44, 59, 64, 91, 94, 123, 127,
    47, 96, 0, 44, 58, 64, 91, 94, 123, 127, 10, 13, 47, 60, 61, 62,
    96, 0, 44, 59, 64, 91, 94, 123, 127, 10, 47, 96, 0, 44, 59, 64,
    91, 94, 123, 127, 62, 47, 96, 0, 44, 58, 64, 91, 94, 123, 127, 47,
    58, 96, 0, 44, 59, 64, 91, 94, 123, 127, 47, 96, 0, 44, 58, 64,
    91, 94, 123, 127, 60, 60, 60, 64, 96, 0, 32, 34, 44, 58, 62, 91,
    94, 123, 127, 60, 64, 96, 0, 32, 34, 44, 58, 62, 91, 94, 123, 127,
    60, 60, 47, 60, 60, 60, 60, 47, 60, 60, 0
  ]

  LIBOGA_SINGLE_LENGTHS = [
    0, 4, 1, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1,
    3, 2, 1, 1, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 4, 2, 3, 2, 4, 4, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 14, 1, 2, 4, 4, 4, 4,
    4, 4, 4, 4, 4, 4, 5, 2, 1, 2, 3, 3, 3, 4, 1, 3,
    3, 2, 7, 1, 3, 1, 2, 3, 2, 7, 1, 2, 1, 2, 3, 2,
    1, 1, 3, 3, 1, 1, 2, 1, 1, 1, 2, 1
  ]

  LIBOGA_RANGE_LENGTHS = [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0,
    4, 4, 0, 0, 4, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 4, 1, 4, 4, 4, 4, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 0, 4, 4, 4, 4, 4,
    4, 4, 4, 4, 4, 4, 4, 4, 0, 4, 4, 4, 4, 1, 0, 1,
    1, 0, 4, 0, 4, 0, 4, 4, 4, 4, 0, 4, 0, 4, 4, 4,
    0, 0, 5, 5, 0, 0, 0, 0, 0, 0, 0, 0
  ]

  LIBOGA_INDEX_OFFSETS = [
    0, 0, 5, 7, 10, 13, 16, 19, 22, 25, 29, 31, 33, 35, 37, 39,
    41, 49, 56, 58, 60, 67, 74, 76, 78, 80, 82, 84, 86, 88, 90, 92,
    94, 96, 98, 100, 102, 111, 115, 123, 130, 139, 148, 150, 152, 154, 156, 158,
    160, 162, 164, 166, 168, 170, 172, 174, 176, 178, 197, 199, 206, 215, 224, 233,
    242, 251, 260, 269, 278, 287, 296, 306, 313, 315, 322, 330, 338, 346, 352, 354,
    359, 364, 367, 379, 381, 389, 391, 398, 406, 413, 425, 427, 434, 436, 443, 451,
    458, 460, 462, 471, 480, 482, 484, 487, 489, 491, 493, 496
  ]

  LIBOGA_TRANS_TARGS = [
    2, 3, 10, 3, 35, 35, 35, 4, 4, 35, 5, 5, 35, 6, 6, 35,
    7, 7, 35, 8, 8, 35, 9, 9, 35, 37, 37, 37, 35, 11, 35, 12,
    35, 13, 35, 14, 35, 15, 35, 35, 35, 35, 35, 40, 35, 35, 35, 35,
    38, 35, 35, 35, 35, 35, 35, 39, 42, 42, 45, 45, 82, 82, 82, 82,
    82, 82, 88, 89, 89, 89, 89, 89, 89, 95, 23, 100, 24, 100, 25, 100,
    26, 100, 27, 100, 28, 100, 100, 100, 30, 104, 31, 104, 32, 104, 33, 104,
    34, 104, 104, 104, 36, 35, 1, 35, 16, 35, 35, 35, 35, 35, 35, 37,
    37, 37, 35, 35, 17, 35, 35, 35, 35, 35, 38, 35, 35, 35, 35, 35,
    35, 39, 35, 17, 35, 41, 35, 35, 35, 35, 38, 35, 17, 35, 38, 35,
    35, 35, 35, 38, 44, 43, 42, 43, 18, 42, 47, 46, 45, 46, 19, 45,
    50, 49, 48, 49, 48, 48, 51, 52, 51, 52, 53, 54, 53, 54, 55, 56,
    55, 56, 57, 57, 58, 57, 57, 57, 0, 57, 60, 65, 57, 0, 60, 65,
    0, 0, 0, 0, 59, 57, 57, 57, 57, 57, 57, 57, 57, 59, 57, 61,
    57, 61, 57, 57, 57, 57, 59, 57, 62, 57, 62, 57, 57, 57, 57, 59,
    57, 63, 57, 63, 57, 57, 57, 57, 59, 57, 64, 57, 64, 57, 57, 57,
    57, 59, 57, 59, 57, 59, 57, 57, 57, 57, 59, 57, 66, 57, 66, 57,
    57, 57, 57, 59, 57, 67, 57, 67, 57, 57, 57, 57, 59, 57, 68, 57,
    68, 57, 57, 57, 57, 59, 57, 69, 57, 69, 57, 57, 57, 57, 59, 57,
    59, 57, 59, 57, 57, 57, 57, 59, 70, 70, 70, 72, 70, 70, 70, 70,
    70, 71, 70, 70, 70, 70, 70, 70, 71, 70, 70, 0, 0, 0, 0, 0,
    0, 74, 73, 73, 73, 73, 73, 73, 73, 74, 75, 75, 75, 75, 75, 75,
    75, 76, 75, 75, 75, 75, 75, 75, 75, 76, 78, 77, 77, 77, 77, 77,
    77, 77, 79, 79, 79, 79, 80, 79, 79, 79, 79, 80, 81, 81, 81, 82,
    83, 85, 86, 82, 82, 82, 82, 82, 82, 82, 84, 82, 82, 82, 82, 82,
    82, 82, 82, 82, 84, 82, 82, 82, 82, 82, 82, 82, 82, 87, 82, 20,
    82, 82, 82, 82, 82, 87, 82, 82, 82, 82, 82, 82, 88, 89, 90, 92,
    93, 89, 89, 89, 89, 89, 89, 89, 91, 89, 89, 89, 89, 89, 89, 89,
    89, 91, 89, 89, 89, 89, 89, 89, 89, 89, 94, 89, 21, 89, 89, 89,
    89, 89, 94, 89, 89, 89, 89, 89, 89, 95, 99, 97, 98, 97, 98, 97,
    97, 97, 97, 97, 97, 97, 96, 98, 97, 97, 97, 97, 97, 97, 97, 96,
    102, 101, 100, 101, 22, 103, 100, 103, 100, 106, 105, 104, 105, 29, 107, 104,
    107, 104, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35,
    35, 35, 35, 42, 45, 82, 89, 100, 100, 100, 100, 100, 100, 100, 104, 104,
    104, 104, 104, 104, 35, 35, 35, 35, 35, 35, 42, 42, 45, 45, 48, 48,
    51, 53, 55, 57, 57, 57, 57, 57, 57, 57, 57, 57, 57, 57, 57, 70,
    70, 73, 75, 77, 79, 82, 82, 82, 82, 82, 82, 89, 89, 89, 89, 89,
    89, 96, 96, 96, 100, 100, 100, 104, 104, 104, 0
  ]

  LIBOGA_TRANS_ACTIONS = [
    0, 0, 0, 0, 161, 145, 161, 0, 0, 161, 0, 0, 161, 0, 0, 161,
    0, 0, 161, 0, 0, 161, 0, 0, 161, 1, 1, 1, 161, 0, 161, 0,
    161, 0, 161, 0, 161, 0, 161, 147, 161, 161, 161, 189, 161, 161, 161, 161,
    189, 163, 163, 163, 163, 163, 163, 0, 9, 13, 15, 19, 105, 105, 105, 105,
    105, 105, 0, 125, 125, 125, 125, 125, 125, 0, 0, 137, 0, 137, 0, 137,
    0, 137, 0, 137, 0, 137, 133, 137, 0, 143, 0, 143, 0, 143, 0, 143,
    0, 143, 139, 143, 7, 153, 0, 151, 0, 159, 159, 159, 159, 159, 149, 1,
    1, 1, 155, 163, 0, 163, 163, 163, 163, 163, 189, 157, 157, 157, 157, 157,
    157, 0, 157, 0, 157, 189, 157, 157, 157, 157, 189, 157, 0, 157, 186, 157,
    157, 157, 157, 189, 177, 1, 11, 1, 0, 11, 177, 1, 17, 1, 0, 17,
    1, 1, 23, 1, 21, 23, 25, 1, 27, 1, 29, 1, 31, 1, 33, 1,
    35, 1, 47, 45, 0, 47, 41, 39, 0, 43, 0, 0, 37, 0, 0, 0,
    0, 0, 0, 0, 183, 45, 51, 53, 53, 53, 53, 53, 53, 183, 49, 0,
    49, 0, 49, 49, 49, 49, 183, 49, 0, 49, 0, 49, 49, 49, 49, 183,
    49, 0, 49, 0, 49, 49, 49, 49, 183, 49, 0, 49, 0, 49, 49, 49,
    49, 183, 49, 180, 49, 180, 49, 49, 49, 49, 183, 49, 0, 49, 0, 49,
    49, 49, 49, 183, 49, 0, 49, 0, 49, 49, 49, 49, 183, 49, 0, 49,
    0, 49, 49, 49, 49, 183, 49, 0, 49, 0, 49, 49, 49, 49, 183, 49,
    180, 49, 180, 49, 49, 49, 49, 183, 195, 192, 168, 1, 168, 168, 168, 168,
    168, 1, 57, 57, 57, 57, 57, 57, 0, 55, 59, 0, 0, 0, 0, 0,
    0, 0, 63, 61, 63, 63, 63, 63, 63, 0, 171, 198, 171, 171, 171, 171,
    171, 1, 67, 65, 67, 67, 67, 67, 67, 0, 1, 174, 69, 69, 174, 71,
    174, 73, 75, 75, 75, 75, 0, 77, 77, 77, 77, 0, 81, 79, 83, 85,
    0, 0, 0, 89, 91, 95, 95, 95, 95, 95, 0, 85, 97, 101, 87, 101,
    101, 101, 101, 101, 0, 93, 103, 103, 103, 103, 103, 103, 103, 7, 99, 0,
    99, 99, 99, 99, 99, 7, 99, 99, 99, 99, 99, 99, 0, 107, 0, 0,
    0, 109, 111, 115, 115, 115, 115, 115, 0, 107, 117, 121, 121, 121, 121, 121,
    121, 0, 113, 123, 123, 123, 123, 123, 123, 123, 7, 119, 0, 119, 119, 119,
    119, 119, 7, 119, 119, 119, 119, 119, 119, 0, 165, 1, 165, 1, 165, 1,
    1, 1, 1, 1, 1, 1, 129, 165, 1, 1, 1, 1, 1, 1, 1, 127,
    177, 1, 135, 1, 0, 1, 135, 1, 135, 177, 1, 141, 1, 0, 1, 141,
    1, 141, 161, 161, 161, 161, 161, 161, 161, 161, 161, 161, 161, 161, 161, 161,
    161, 161, 163, 13, 19, 105, 125, 137, 137, 137, 137, 137, 137, 137, 143, 143,
    143, 143, 143, 143, 159, 155, 163, 157, 157, 157, 11, 11, 17, 17, 23, 23,
    27, 31, 35, 51, 53, 49, 49, 49, 49, 49, 49, 49, 49, 49, 49, 57,
    59, 63, 67, 73, 77, 97, 101, 103, 103, 99, 99, 117, 121, 123, 123, 119,
    119, 131, 131, 131, 135, 135, 135, 141, 141, 141, 0
  ]

  LIBOGA_TO_STATE_ACTIONS = [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 3, 0, 0, 3, 0, 0,
    3, 0, 0, 3, 0, 3, 0, 3, 0, 3, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 3, 0, 0, 3, 0, 3, 0, 3, 0, 3,
    0, 3, 3, 0, 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0,
    3, 0, 0, 0, 3, 0, 0, 0, 3, 0, 0, 0
  ]

  LIBOGA_FROM_STATE_ACTIONS = [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 5, 0, 0, 0, 0, 0, 0, 5, 0, 0, 5, 0, 0,
    5, 0, 0, 5, 0, 5, 0, 5, 0, 5, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 5, 0, 0, 5, 0, 5, 0, 5, 0, 5,
    0, 5, 5, 0, 0, 0, 0, 0, 0, 5, 0, 0, 0, 0, 0, 0,
    5, 0, 0, 0, 5, 0, 0, 0, 5, 0, 0, 0
  ]

  LIBOGA_EOF_TRANS = [
    0, 514, 514, 514, 514, 514, 514, 514, 514, 514, 514, 514, 514, 514, 514, 514,
    514, 535, 516, 517, 518, 519, 526, 526, 526, 526, 526, 526, 526, 532, 532, 532,
    532, 532, 532, 0, 533, 534, 535, 538, 538, 538, 0, 540, 540, 0, 542, 542,
    0, 544, 544, 0, 545, 0, 546, 0, 547, 0, 548, 549, 559, 559, 559, 559,
    559, 559, 559, 559, 559, 559, 0, 560, 561, 0, 562, 0, 563, 0, 564, 0,
    565, 0, 0, 566, 567, 569, 569, 571, 571, 0, 572, 573, 575, 575, 577, 577,
    0, 580, 580, 580, 0, 583, 583, 583, 0, 586, 586, 586
  ]

  LIBOGA_START = 35
  LIBOGA_ERROR = 0

  def reset_native
    @liboga_state = [LIBOGA_START, 0, 0, 0, [0, 0, 0, 0]]
    nil
  end

  def advance_native(data_block)
    html_p = html? == true
    data = data_block
    unless data.is_a?(String)
      unless data.respond_to?(:to_str)
        shown = data.nil? ? "nil" : data == true ? "true" : data == false ? "false" : data.class.to_s
        raise TypeError, "no implicit conversion of #{shown} into String"
      end
      data = data.to_str
    end
    raise ArgumentError, "string contains null byte" if data.include?("\0")

    actions = LIBOGA_ACTIONS
    key_offsets = LIBOGA_KEY_OFFSETS
    trans_keys = LIBOGA_TRANS_KEYS
    single_lengths = LIBOGA_SINGLE_LENGTHS
    range_lengths = LIBOGA_RANGE_LENGTHS
    index_offsets = LIBOGA_INDEX_OFFSETS
    trans_targs = LIBOGA_TRANS_TARGS
    trans_actions = LIBOGA_TRANS_ACTIONS
    to_state_actions = LIBOGA_TO_STATE_ACTIONS
    from_state_actions = LIBOGA_FROM_STATE_ACTIONS
    eof_trans = LIBOGA_EOF_TRANS

    state = @liboga_state
    cs = state[0]
    act = state[1]
    lines = state[2]
    top = state[3]
    stack = state[4]

    p = 0
    pe = data.bytesize
    eof = pe
    ts = 0
    te = 0
    mark = 0
    trans = 0

    l_start = 0
    l_resume = 10
    l_trans = 15
    l_again = 20
    l_test_eof = 30
    l_out = 40
    _goto_level = l_start

    begin
      while true
        if _goto_level <= l_start
          if p == pe
            _goto_level = l_test_eof
            next
          end
          if cs == 0
            _goto_level = l_out
            next
          end
        end

        if _goto_level <= l_resume
          ts = p if from_state_actions[cs] == 5

          byte = data.getbyte(p)
          keys = key_offsets[cs]
          trans = index_offsets[cs]
          found = false
          klen = single_lengths[cs]
          if klen > 0
            lower = keys
            upper = keys + klen - 1
            while upper >= lower
              mid = lower + ((upper - lower) >> 1)
              key = trans_keys[mid]
              if byte < key
                upper = mid - 1
              elsif byte > key
                lower = mid + 1
              else
                trans += mid - keys
                found = true
                break
              end
            end
            unless found
              keys += klen
              trans += klen
            end
          end
          unless found
            klen = range_lengths[cs]
            if klen > 0
              lower = keys
              upper = keys + (klen << 1) - 2
              while upper >= lower
                mid = lower + (((upper - lower) >> 1) & ~1)
                if byte < trans_keys[mid]
                  upper = mid - 2
                elsif byte > trans_keys[mid + 1]
                  lower = mid + 2
                else
                  trans += (mid - keys) >> 1
                  found = true
                  break
                end
              end
              trans += klen unless found
            end
          end
        end

        if _goto_level <= l_trans
          cs = trans_targs[trans]
          if trans_actions[trans] != 0
            acts = trans_actions[trans]
            nacts = actions[acts]
            acts += 1
            while nacts > 0
              nacts -= 1
              id = actions[acts]
              acts += 1
              case id
              when 0
                lines += 1 if data.getbyte(p) == 10
              when 1
                mark = p
              when 4
                te = p + 1
              when 5
                te = p + 1
                on_comment_end
                cs = 35
              when 6
                te = p
                p -= 1
                on_comment_body(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 7
                p = te - 1
                on_comment_body(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 8
                te = p + 1
                on_cdata_end
                cs = 35
              when 9
                te = p
                p -= 1
                on_cdata_body(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 10
                p = te - 1
                on_cdata_body(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 11
                te = p + 1
                on_proc_ins_end
                cs = 35
              when 12
                te = p
                p -= 1
                on_proc_ins_body(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 13
                te = p + 1
                on_string_squote
                top -= 1
                cs = stack[top]
                _goto_level = l_again
                break
              when 14
                te = p
                p -= 1
                on_string_body(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 15
                te = p + 1
                on_string_dquote
                top -= 1
                cs = stack[top]
                _goto_level = l_again
                break
              when 16
                te = p
                p -= 1
                on_string_body(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 17
                te = p + 1
                cs = 57
              when 18
                te = p
                p -= 1
                on_doctype_inline(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 19
                act = 13
              when 20
                act = 17
              when 21
                te = p + 1
                cs = 55
              when 22
                te = p + 1
                on_string_squote
                stack[top] = cs
                top += 1
                cs = 51
                _goto_level = l_again
                break
              when 23
                te = p + 1
                on_string_dquote
                stack[top] = cs
                top += 1
                cs = 53
                _goto_level = l_again
                break
              when 24
                te = p + 1
                on_doctype_end
                cs = 35
              when 25
                te = p + 1
                advance_line(1)
              when 26
                te = p + 1
              when 27
                te = p
                p -= 1
                on_doctype_name(data.byteslice(ts, te - ts))
              when 28
                te = p
                p -= 1
                advance_line(1)
              when 29
                case act
                when 13
                  p = te - 1
                  on_doctype_type(data.byteslice(ts, te - ts))
                when 17
                  p = te - 1
                  on_doctype_name(data.byteslice(ts, te - ts))
                end
              when 30
                te = p + 1
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
                on_xml_decl_end
                cs = 35
              when 31
                te = p + 1
                on_string_squote
                stack[top] = cs
                top += 1
                cs = 51
                _goto_level = l_again
                break
              when 32
                te = p + 1
                on_string_dquote
                stack[top] = cs
                top += 1
                cs = 53
                _goto_level = l_again
                break
              when 33
                te = p + 1
              when 34
                te = p
                p -= 1
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
                on_attribute(data.byteslice(ts, te - ts))
              when 35
                te = p
                p -= 1
              when 36
                te = p + 1
                if !html_p
                  on_element_ns(data.byteslice(ts, te - ts - 1))
                end
              when 37
                te = p
                p -= 1
                on_element_name(data.byteslice(ts, te - ts))
                if html_p
                  cs = 89
                else
                  cs = 82
                end
              when 38
                te = p + 1
              when 39
                te = p + 1
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
                cs = 35
              when 40
                te = p + 1
              when 41
                te = p
                p -= 1
                on_element_end(data.byteslice(ts, te - ts))
              when 42
                te = p + 1
              when 43
                te = p + 1
                p -= 1
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
                cs = 81
              when 44
                te = p + 1
                p -= 1
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
                if html_p
                  cs = 79
                else
                  top -= 1
                  cs = stack[top]
                  _goto_level = l_again
                  break
                end
              when 45
                te = p
                p -= 1
              when 46
                te = p + 1
                p -= 1
                top -= 1
                cs = stack[top]
                _goto_level = l_again
                break
              when 47
                te = p
                p -= 1
                on_string_squote
                on_string_body(data.byteslice(ts, te - ts))
                on_string_squote
              when 48
                te = p + 1
                on_string_squote
                cs = 51
              when 49
                te = p + 1
                on_string_dquote
                cs = 53
              when 50
                te = p + 1
                p -= 1
                top -= 1
                cs = stack[top]
                _goto_level = l_again
                break
              when 51
                te = p + 1
                advance_line(1)
              when 52
                te = p + 1
                on_attribute_ns(data.byteslice(ts, te - ts - 1))
              when 53
                te = p + 1
                stack[top] = cs
                top += 1
                cs = 77
                _goto_level = l_again
                break
              when 54
                te = p + 1
                on_element_open_end
                cs = 35
              when 55
                te = p + 1
                on_element_end
                cs = 35
              when 56
                te = p + 1
              when 57
                te = p
                p -= 1
                advance_line(1)
              when 58
                te = p
                p -= 1
              when 59
                te = p
                p -= 1
                on_attribute(data.byteslice(ts, te - ts))
              when 60
                te = p
                p -= 1
              when 61
                p = te - 1
              when 62
                te = p + 1
                advance_line(1)
              when 63
                te = p + 1
                stack[top] = cs
                top += 1
                cs = 77
                _goto_level = l_again
                break
              when 64
                te = p + 1
                on_element_open_end
                if html_script?
                  cs = 100
                elsif html_style?
                  cs = 104
                else
                  cs = 35
                end
              when 65
                te = p + 1
                on_element_end
                cs = 35
              when 66
                te = p + 1
              when 67
                te = p
                p -= 1
                advance_line(1)
              when 68
                te = p
                p -= 1
              when 69
                te = p
                p -= 1
                on_attribute(data.byteslice(ts, te - ts))
              when 70
                te = p
                p -= 1
              when 71
                p = te - 1
              when 72
                te = p + 1
                on_text(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
                cs = 35
              when 73
                te = p + 1
                on_text(data.byteslice(ts, mark - ts))
                p = mark - 1
                mark = 0
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
                cs = 35
              when 74
                te = p
                p -= 1
                on_text(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
                cs = 35
              when 75
                te = p + 1
                on_element_end
                cs = 35
              when 76
                te = p
                p -= 1
                on_text(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 77
                p = te - 1
                on_text(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 78
                te = p + 1
                on_element_end
                cs = 35
              when 79
                te = p
                p -= 1
                on_text(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 80
                p = te - 1
                on_text(data.byteslice(ts, te - ts))
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
              when 81
                act = 62
              when 82
                act = 65
              when 83
                te = p + 1
                on_comment_start
                cs = 42
              when 84
                te = p + 1
                on_cdata_start
                cs = 45
              when 85
                te = p + 1
                p -= 1
                cs = 73
              when 86
                te = p + 1
                cs = 75
              when 87
                te = p + 1
                p -= 1
                cs = 96
              when 88
                te = p
                p -= 1
                on_doctype_start
                if lines > 0
                  advance_line(lines)
                  lines = 0
                end
                cs = 57
              when 89
                te = p
                p -= 1
                on_proc_ins_start
                on_proc_ins_name(data.byteslice(ts + 2, te - ts - 2))
                cs = 48
              when 90
                te = p
                p -= 1
                p -= 1
                cs = 96
              when 91
                p = te - 1
                p -= 1
                cs = 96
              when 92
                case act
                when 62
                  p = te - 1
                  on_xml_decl_start
                  cs = 70
                when 65
                  p = te - 1
                  on_proc_ins_start
                  on_proc_ins_name(data.byteslice(ts + 2, te - ts - 2))
                  cs = 48
                end
              end
            end
          end
        end

        if _goto_level <= l_again
          ts = 0 if to_state_actions[cs] == 3
          if cs == 0
            _goto_level = l_out
            next
          end
          p += 1
          if p != pe
            _goto_level = l_resume
            next
          end
        end

        if _goto_level <= l_test_eof
          if p == eof
            if eof_trans[cs] > 0
              trans = eof_trans[cs] - 1
              _goto_level = l_trans
              next
            end
          end
        end

        break
      end
      state[2] = lines
    ensure
      state[0] = cs
      state[1] = act
      state[3] = top
    end

    nil
  end
end
