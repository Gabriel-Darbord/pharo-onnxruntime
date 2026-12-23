# Tensors

A tensor is a block of elements of one type, with a shape. The elements are in
row-major order: the last dimension varies first. The shape `#()` is the one of a
single value.

## Make one

From nested arrays, which give the shape:

```smalltalk
ORTTensor from: #( #( 1 2 3 ) #( 4 5 6 ) ) type: #float.
```

From a flat array and a shape:

```smalltalk
ORTTensor fromArray: #( 1 2 3 4 5 6 ) shape: #( 2 3 ) type: #float.
```

From bytes that are already as ONNX Runtime wants them, in row-major order and
with each element in little-endian order. This is the fastest way. It takes a
`ByteArray` and nothing else:

```smalltalk
ORTTensor fromBytes: aByteArray shape: #( 224 224 3 ) type: #uint8.
```

Each of these exists with `do:`, which closes the tensor after the block. The
elements, the bytes and the shape are copied: you can change yours afterwards.

## Read it

```smalltalk
tensor type.            "#float"
tensor shape.           "#(2 3)"
tensor size.            "6"
tensor values.          "#(1.0 2.0 3.0 4.0 5.0 6.0)"
tensor asNestedArray.   "#(#(1.0 2.0 3.0) #(4.0 5.0 6.0))"
tensor bytes.           "a ByteArray"
```

Each of them copies. What you change in the copy does not change the tensor.

## Element types

A type has the name that ONNX gives it, in lowercase.

| Types | Pharo values | Notes |
| --- | --- | --- |
| `float` `double` | numbers | `double` is what a Pharo `Float` is |
| `float16` `bfloat16` | numbers | 16 bits |
| `float8e4m3fn` `float8e4m3fnuz` `float8e5m2` `float8e5m2fnuz` | numbers | 8 bits |
| `float4e2m1` | numbers | 4 bits; no infinity and no NaN |
| `float8e8m0` | powers of two | 8 bits, only an exponent; no zero |
| `int2` `int4` `int8` `int16` `int32` `int64` | integers | |
| `uint2` `uint4` `uint8` `uint16` `uint32` `uint64` | integers | |
| `bool` | `true` and `false` | |
| `string` | strings | in UTF-8, without a null character; the byte order mark (U+FEFF) is kept like any other character; `bytes` and `fromBytes:shape:type:` are errors |

Elements of 2 and 4 bits share a byte, the first element in the low bits.

ONNX has more types. ONNX Runtime 1.32.0 makes no tensor of these, so neither
does this project: `complex64`, `complex128`, `float6e2m3` and `float6e3m2`.

## Values that do not fit

They are an `ORTInvalidTensorError`, before anything native is made:

- The number of elements is not the one of the shape, or nested arrays do not all
  have the same size.
- An integer is out of the range of the type. It is never cut.
- A value has another kind: `1.0` or `true` for an integer type, `1` for `bool`.
- A finite number is beyond the largest value of a floating-point type. It does
  not become an infinity.
- An infinity or a NaN is given to a type that has none.
- A string has a null character, or a character that UTF-8 does not have.

A number between two values of a floating-point type becomes the nearest one. When
both are as near, it becomes the even one, as in the standard IEEE 754. Integers and
fractions are rounded once, from their exact value.
`float8e8m0` does not round: a number that is not a power of two is an error.

Pharo has one NaN. When you read a NaN and write it again, its sign and its other
bits can change. `bytes` keeps them.
