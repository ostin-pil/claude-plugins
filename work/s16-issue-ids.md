# Number knowledge-kit issues by session

- done_when: two branches that each add an issue get different ids without looking at each other

/issues adds one to the highest ISS number, so parallel branches collide. It is the most
common collision in the projects that number things. Work items already avoid it with
s<N>-<slug>.
