"
I read a library of Windows, a file of the format Portable Executable, to know whether all its bytes were written. Windows checks almost nothing: it loads a library whose end is made of zeros, and the process ends when it uses them.

The header holds a sum of all the bytes of the file. The builds of Microsoft have it, and I compute it again. A library that somebody built can have 0 there, which means that there is no sum. Then I only look whether the last part of the file is made of zeros.

Example:

	file := 'C:\onnxruntime\lib\onnxruntime.dll' asFileReference.
	file binaryReadStreamDo: [ :stream |
		(ORTPortableExecutable on: stream size: file size) damage ]

Instance variables:
- stream: the bytes of the file
- size: how many bytes the file has
- start: where the header of the format begins, after a small program for older systems
"
Class {
	#name : 'ORTPortableExecutable',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'size',
		'start'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'instance creation' }
ORTPortableExecutable class >> on: aStream size: aSize [

	^ self new
		  stream: aStream size: aSize;
		  yourself
]

{ #category : 'private' }
ORTPortableExecutable >> blockSize [
	"How many bytes to read at once."

	^ 1024 * 1024
]

{ #category : 'private' }
ORTPortableExecutable >> bytesAt: anOffset size: aNumber [

	stream position: anOffset.
	^ stream next: aNumber
]

{ #category : 'private' }
ORTPortableExecutable >> certificates [
	"The signature of who built the library, after the sections. It is the fifth of the pairs of numbers that end the optional header. In a library of 64 bits, they begin at 112."

	| entry |
	entry := self optionalHeaderStart + 112 + (4 * 8).
	entry + 8 > self sectionsStart ifTrue: [ ^ #(  ) ].
	^ { ((self numberAt: entry size: 4) -> (self numberAt: entry + 4 size: 4)) }
]

{ #category : 'private' }
ORTPortableExecutable >> checksum [

	^ self numberAt: self checksumStart size: 4
]

{ #category : 'private' }
ORTPortableExecutable >> checksumStart [

	^ self optionalHeaderStart + 64
]

{ #category : 'private' }
ORTPortableExecutable >> computedChecksum [
	"Add the numbers of 16 bits of the file, except the checksum, and each time what does not fit in 16 bits. Then add the size of the file.
	The sum of the numbers of 32 bits has the same rest when it is divided by 16rFFFF, and is faster to compute."

	| rest |
	rest := self sumOfNumbers - self checksum \\ 16rFFFF.
	rest = 0 ifTrue: [ rest := 16rFFFF ].
	^ rest + size
]

{ #category : 'private' }
ORTPortableExecutable >> cutBefore: anOffset [

	^ 'it is cut short, with {1} bytes of {2}' format: {
			  size.
			  anOffset }
]

{ #category : 'accessing' }
ORTPortableExecutable >> damage [
	"What is wrong with the file, or nil."

	| parts expected |
	size < 64 ifTrue: [ ^ self cutBefore: 64 ].
	start := self numberAt: 60 size: 4.
	self sectionsEnd > size ifTrue: [ ^ self cutBefore: self sectionsEnd ].
	parts := self sections , self certificates.
	expected := parts inject: self sectionsEnd into: [ :end :part | end max: part key + part value ].
	size < expected ifTrue: [ ^ self cutBefore: expected ].
	(self checksum = 0 or: [ self checksum = self computedChecksum ]) ifFalse: [
		^ 'the sum of its bytes is not the one that its header gives' ].
	(self lacksItsEnd: parts) ifTrue: [ ^ 'its end was never written and holds zeros' ].
	^ nil
]

{ #category : 'private' }
ORTPortableExecutable >> lacksItsEnd: parts [
	"Whether the last part that has bytes is made of zeros."

	| last |
	last := (parts select: [ :each | each value > 0 ])
		        ifEmpty: [ ^ false ]
		        ifNotEmpty: [ :written | written detectMax: [ :each | each key ] ].
	^ (self bytesAt: last key size: last value) allSatisfy: [ :each | each = 0 ]
]

{ #category : 'private' }
ORTPortableExecutable >> numberAt: anOffset size: aNumber [
	"A little-endian number."

	^ (self bytesAt: anOffset size: aNumber) reversed asInteger
]

{ #category : 'private' }
ORTPortableExecutable >> optionalHeaderStart [
	"The mark of the format and a header of 20 bytes come first."

	^ start + 24
]

{ #category : 'private' }
ORTPortableExecutable >> sections [
	"Where the bytes of each section begin in the file, and how many there are."

	^ (self sectionsStart to: self sectionsEnd - 1 by: 40) collect: [ :each |
		  (self numberAt: each + 20 size: 4) -> (self numberAt: each + 16 size: 4) ]
]

{ #category : 'private' }
ORTPortableExecutable >> sectionsEnd [
	"The end of the table of sections, with 40 bytes for each one. When the file ends before the header says how many there are, the end of that header."

	self optionalHeaderStart > size ifTrue: [ ^ self optionalHeaderStart ].
	^ self sectionsStart + ((self numberAt: start + 6 size: 2) * 40)
]

{ #category : 'private' }
ORTPortableExecutable >> sectionsStart [

	^ self optionalHeaderStart + (self numberAt: start + 20 size: 2)
]

{ #category : 'initialization' }
ORTPortableExecutable >> stream: aStream size: aSize [

	stream := aStream.
	size := aSize
]

{ #category : 'private' }
ORTPortableExecutable >> sumOfNumbers [
	"Of the numbers of 32 bits. The file ends as if zeros completed the last one."

	| sum block |
	sum := 0.
	block := ByteArray new: self blockSize.
	stream position: 0.
	0 to: size - 1 by: block size do: [ :position |
			| count |
			count := stream readInto: block startingAt: 1 count: block size.
			block from: count + 1 to: block size put: 0.
			0 to: count - 1 by: 4 do: [ :offset | sum := sum + (block uint32AtOffset: offset) ] ].
	^ sum
]
