"
I read the code signature of a library of macOS, to know whether the end of the file was written. The signature is the last part of the file. It holds a hash of each page, in tables that are named code directories. When a page is used and its hash is wrong, macOS ends the process.

I do not compute the hashes, because this would take long: I only look for a table whose last hash is made of zeros.

Example:

	'/usr/local/lib/libonnxruntime.dylib' asFileReference binaryReadStreamDo: [ :stream |
		(ORTMachOSignature on: stream size: stream size start: 0) lacksHashes ]

Instance variables:
- stream: the bytes of the file
- size: how many bytes the file has
- start: where the library begins, which is not 0 in a file for several processors
"
Class {
	#name : 'ORTMachOSignature',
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
ORTMachOSignature class >> on: aStream size: aSize start: aNumber [

	^ self new
		  stream: aStream size: aSize start: aNumber;
		  yourself
]

{ #category : 'private' }
ORTMachOSignature >> bytesAt: anOffset size: aNumber [
	"The offset is from the beginning of the library."

	| position |
	position := start + anOffset.
	position + aNumber > size ifTrue: [ self errorSubscriptBounds: position + aNumber ].
	stream position: position.
	^ stream next: aNumber
]

{ #category : 'private' }
ORTMachOSignature >> codeDirectories [
	"Where the code directories begin. The signature begins with a list of its parts: the first directory has the type 0, and those with other kinds of hashes have the types from 16r1000."

	| signature count |
	signature := self signatureStart ifNil: [ ^ #(  ) ].
	(self numberAt: signature) = 16rFADE0CC0 ifFalse: [ ^ #(  ) ].
	count := self numberAt: signature + 8.
	^ (signature + 12 to: signature + 4 + (count * 8) by: 8)
		  select: [ :entry |
				  | type |
				  type := self numberAt: entry.
				  type = 0 or: [ type between: 16r1000 and: 16r1004 ] ]
		  thenCollect: [ :entry | signature + (self numberAt: entry + 4) ]
]

{ #category : 'testing' }
ORTMachOSignature >> lacksHashes [
	"Whether the end of the signature is not there, although its beginning is. False when there is no signature, and when a part of it would be after the end of the file: macOS refuses such a file without ending the process."

	^ [ self codeDirectories anySatisfy: [ :each | self lacksLastHashOf: each ] ]
		  on: SubscriptOutOfBounds
		  do: [ false ]
]

{ #category : 'private' }
ORTMachOSignature >> lacksLastHashOf: aDirectory [

	| count hashSize hashes |
	hashes := aDirectory + (self numberAt: aDirectory + 16).
	count := self numberAt: aDirectory + 28.
	hashSize := (self bytesAt: aDirectory + 36 size: 1) first.
	^ (self bytesAt: hashes + (count - 1 * hashSize) size: hashSize) allSatisfy: [ :each | each = 0 ]
]

{ #category : 'private' }
ORTMachOSignature >> littleNumberAt: anOffset [
	"The rest of the file is in little-endian order."

	^ (self bytesAt: anOffset size: 4) reversed asInteger
]

{ #category : 'private' }
ORTMachOSignature >> numberAt: anOffset [
	"The signature is in big-endian order."

	^ (self bytesAt: anOffset size: 4) asInteger
]

{ #category : 'private' }
ORTMachOSignature >> signatureStart [
	"The header of 32 bytes is followed by commands, each with its type and its size. The one of type 29 says where the signature is. Nil when there is none."

	| command |
	(self bytesAt: 0 size: 4) = ORTBinaryFormat machOMark ifFalse: [ ^ nil ].
	command := 32.
	(self littleNumberAt: 16) timesRepeat: [
			(self littleNumberAt: command) = 29 ifTrue: [ ^ self littleNumberAt: command + 8 ].
			command := command + ((self littleNumberAt: command + 4) max: 8) ].
	^ nil
]

{ #category : 'initialization' }
ORTMachOSignature >> stream: aStream size: aSize start: aNumber [

	stream := aStream.
	size := aSize.
	start := aNumber
]
