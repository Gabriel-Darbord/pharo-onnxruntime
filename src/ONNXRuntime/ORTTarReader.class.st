"
I read the regular files of a tar archive, one after the other. Pharo has no class for this format. I skip everything else: directories, links and the records that only extend a header.

Example:

	(ORTTarReader on: (GZipReadStream on: archiveBytes)) filesDo: [ :name :contents |
		name = 'LICENSE' ifTrue: [ contents value ] ]

The second argument of the block is a block too: a file is copied only when somebody asks for its bytes.

Instance variables:
- stream: a binary stream on the archive, already decompressed
"
Class {
	#name : 'ORTTarReader',
	#superclass : 'Object',
	#instVars : [
		'stream'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'instance creation' }
ORTTarReader class >> on: aBinaryStream [

	^ self new
		  stream: aBinaryStream;
		  yourself
]

{ #category : 'enumerating' }
ORTTarReader >> filesDo: aBlock [
	"Give the block the name of each file and a block that answers its bytes."

	[ stream atEnd ] whileFalse: [
			| header size remaining |
			header := stream next: 512.
			(header allSatisfy: [ :each | each = 0 ]) ifTrue: [ ^ self ].
			size := self sizeIn: header.
			remaining := size + (size negated \\ 512).
			(self isFile: header) ifTrue: [
					aBlock value: (self nameIn: header) value: [
							remaining := remaining - size.
							stream next: size ] ].
			self skip: remaining ]
]

{ #category : 'private' }
ORTTarReader >> isFile: aHeader [
	"The type of an entry is a character: 0, or a null one in old archives, for a file."

	^ #( 0 48 ) includes: (aHeader at: 157)
]

{ #category : 'private' }
ORTTarReader >> nameIn: aHeader [
	"A long name is cut in two, when the header says that it is of the kind ustar."

	| name prefix |
	name := self stringIn: aHeader from: 1 to: 100.
	(self stringIn: aHeader from: 258 to: 262) = 'ustar' ifFalse: [ ^ name ].
	prefix := self stringIn: aHeader from: 346 to: 500.
	^ prefix ifEmpty: [ name ] ifNotEmpty: [
			  '{1}/{2}' format: {
					  prefix.
					  name } ]
]

{ #category : 'private' }
ORTTarReader >> sizeIn: aHeader [

	^ Integer readFrom: (self stringIn: aHeader from: 125 to: 136) trimBoth base: 8
]

{ #category : 'private' }
ORTTarReader >> skip: aSize [
	"The stream may be one that cannot move by itself: read what is not wanted."

	| remaining |
	remaining := aSize.
	[ remaining > 0 ] whileTrue: [
			| read |
			read := (stream next: (remaining min: 65536)) size.
			read = 0 ifTrue: [ ORTLibraryError signal: 'The archive is cut short.' ].
			remaining := remaining - read ]
]

{ #category : 'initialization' }
ORTTarReader >> stream: aBinaryStream [

	stream := aBinaryStream
]

{ #category : 'private' }
ORTTarReader >> stringIn: aHeader from: start to: stop [

	^ ((aHeader copyFrom: start to: stop) copyUpTo: 0) utf8Decoded
]
